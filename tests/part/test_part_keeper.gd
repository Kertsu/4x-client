extends GutTest
## What all parts share, with subjects that only exist here.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const BaseKeeper := preload("res://addons/4x_client/base/base_keeper.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Courier := preload("res://addons/4x_client/connection/courier.gd")
const HandClock := preload("res://tests/support/hand_clock.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const KeptAnswer := preload("res://addons/4x_client/part/kept_answer.gd")
const PartKeeper := preload("res://addons/4x_client/part/part_keeper.gd")
const PartState := preload("res://addons/4x_client/part/part_state.gd")
const Request := preload("res://addons/4x_client/connection/request.gd")
const ScriptedConnection := preload("res://tests/support/scripted_connection.gd")

const LIFE_MS := 10_000

var clock: HandClock
var connection: ScriptedConnection
var courier: Courier
var base: BaseKeeper
var keeper: PartKeeper
## How often the part said that something changed.
var changes: int
var answers: Array[Answer]


class Count:
	extends PartState
	var count: int
	var at_ms: int


func before_each() -> void:
	clock = HandClock.new()
	connection = ScriptedConnection.new()
	courier = Courier.new(connection, clock)
	base = BaseKeeper.new(courier, clock)
	base.adopt(Answer.of(200, JSON.stringify(BaseViews.EMPTY)))
	keeper = PartKeeper.new(courier, clock)
	keeper.changed.connect(func() -> void: changes += 1)
	changes = 0
	answers = []


func test_knows_the_base_and_its_time_while_somebody_is_in() -> void:
	assert_null(keeper.find_base())
	assert_eq(keeper.now_ms(), 0)
	keeper.start(base)
	assert_eq(keeper.find_base(), base.state)
	assert_eq(keeper.now_ms(), base.now_ms())

	keeper.stop()
	assert_null(keeper.find_base())


func test_several_answers_get_old_by_themselves() -> void:
	var lasting := keeper.keep("lasting", _count)
	var passing := keeper.keep("passing", _count_for_a_while)
	keeper.start(base)
	assert_false(keeper.is_known())
	clock.advance(0)
	connection.answer(200, {"count": 1})
	assert_false(keeper.is_known())
	connection.answer(200, {"count": 2})
	assert_true(keeper.is_known())
	assert_eq(changes, 2)

	clock.advance(9.9)
	_ask([lasting, passing])
	assert_eq(connection.pending_count(), 0)
	clock.advance(0.1)
	_ask([lasting, passing])
	assert_eq(_sent().slice(2), ["passing"])
	assert_eq(_count_of(passing), 2)

	connection.answer(200, {"count": 3})
	assert_eq(_count_of(passing), 3)


func test_all_of_it_can_be_made_old_in_one_call() -> void:
	var one := keeper.keep("one", _count)
	var other := keeper.keep("other", _count)
	keeper.start(base)
	_ask([one, other])
	connection.answer(200, {"count": 1})
	connection.answer(200, {"count": 1})
	keeper.outdate()
	keeper.outdate()
	clock.advance(1)
	assert_eq(_sent().size(), 2)

	_ask([one, other])
	connection.answer(200, {"count": 2})
	connection.answer(200, {"count": 2})
	_ask([one, other])
	assert_eq(_sent(), ["one", "other", "one", "other"])


func test_is_outdated_until_an_answer_that_left_after_what_happened() -> void:
	var passing := keeper.keep("passing", _count_for_a_while)
	var before_it: Array[bool] = []
	var note := func(_state: Count) -> void: before_it.append(passing.is_outdated())
	passing.taken.connect(note)
	keeper.start(base)
	_ask([passing])
	connection.answer(200, {"count": 1})
	clock.advance(20)
	_ask([passing])
	assert_false(passing.is_outdated(), "its age alone doesn't count")

	clock.advance(1)
	keeper.outdate()
	connection.answer(200, {"count": 2})
	assert_true(passing.is_outdated(), "this one left before it")
	connection.answer(200, {"count": 3})
	assert_false(passing.is_outdated())
	assert_eq(before_it, [false, true, true])

	keeper.outdate()
	keeper.stop()
	assert_false(passing.is_outdated())
	# It holds what it listens to, so neither would ever go.
	passing.taken.disconnect(note)


func test_an_answer_can_be_added_while_signed_in() -> void:
	keeper.start(base)
	var late := keeper.keep("late", _count)
	_ask([late])
	connection.answer(200, {"count": 7})

	assert_eq(_count_of(late), 7)


func test_an_answer_can_be_somewhere_else_than_under_the_base() -> void:
	var under := keeper.keep("one", _count)
	var elsewhere := keeper.keep("/list?of=things", _count)
	keeper.start(base)
	_ask([under, elsewhere])
	connection.answer(200, {"count": 1})

	assert_eq(connection.sent[0].path, "/bases/base-1/one")
	assert_eq(connection.sent[1].path, "/list?of=things")


func test_gives_a_newer_state_to_the_part_before_it_is_told() -> void:
	var kept := keeper.keep("one", _count)
	var told: Array[String] = []
	kept.taken.connect(func(count: Count) -> void: told.append("taken %d" % count.count))
	keeper.changed.connect(func() -> void: told.append("changed"))
	keeper.start(base)
	_ask([kept])
	connection.answer(200, {"count": 7})

	assert_eq(told, ["taken 7", "changed"])


func test_a_part_can_look_before_it_asks() -> void:
	var kept := keeper.keep("one", _count_for_a_while)
	assert_false(kept.is_due(), "nobody is signed in")
	keeper.start(base)
	assert_true(kept.is_due())
	assert_null(kept.find_state())
	clock.advance(1)
	assert_eq(connection.sent.size(), 0)

	kept.read_again()
	assert_false(kept.is_due(), "it is being read")
	connection.answer(200, {"count": "many"})
	assert_push_error("can't read one: count should be a number")
	assert_false(kept.is_due(), "it waits a little")
	clock.advance(1)
	kept.read_again()
	connection.answer(200, {"count": 1})
	assert_false(kept.is_due())
	assert_not_null(kept.find_state())
	clock.advance(10)
	assert_true(kept.is_due())


func test_an_order_leaves_out_what_does_not_follow_it() -> void:
	keeper.keep("one", _count)
	var other := keeper.keep("other", _count)
	other.follows_orders = false
	keeper.start(base)
	_order()
	connection.answer(200, {})
	connection.answer(200, {"count": 1})

	assert_eq(_sent(), ["do", "one", "base-1"])


func test_looks_something_up_without_keeping_it() -> void:
	assert_eq((await keeper.look_up("/list")).code(), FourXResult.NOT_SIGNED_IN)
	keeper.start(base)
	@warning_ignore("missing_await")
	_keep_lookup()
	assert_eq(connection.sent[0].path, "/list")
	connection.answer(200, {"count": 1})

	assert_eq(answers[0].body, {"count": 1.0})
	assert_eq(changes, 0)


func test_what_is_looked_up_goes_before_the_background() -> void:
	var one := keeper.keep("one", _count)
	var other := keeper.keep("other", _count)
	keeper.start(base)
	_ask([one, other])
	@warning_ignore("missing_await")
	_keep_lookup()
	connection.answer(200, {"count": 1})

	assert_eq(_sent(), ["one", "list"])


func test_a_read_can_give_up_and_be_tried_again() -> void:
	var kept := keeper.keep("one", _count)
	keeper.start(base)
	kept.reader.patience_seconds = 5
	_ask([kept])
	connection.answer_nothing()
	clock.advance(1)
	connection.answer_nothing()
	clock.advance(2)
	connection.answer_nothing()
	assert_true(kept.reader.is_reading())
	clock.advance(2)
	assert_false(kept.reader.is_reading())
	assert_true(kept.is_due(), "at once, because that was no refusal")

	_ask([kept])
	connection.answer(200, {"count": 3})
	assert_eq(_count_of(kept), 3)


## A busy server can tell everybody to wait for longer than that.
func test_a_read_can_give_up_before_it_has_left() -> void:
	var kept := keeper.keep("one", _count)
	keeper.start(base)
	kept.reader.patience_seconds = 5
	@warning_ignore("missing_await")
	courier.deliver(Request.read("/background"), INF)
	connection.answer(503, {"error": "SERVER_BUSY"}, "60")
	clock.advance(1)
	_ask([kept])
	assert_true(kept.reader.is_reading())
	clock.advance(5)

	assert_false(kept.reader.is_reading())
	assert_eq(_sent(), ["background"])


func test_an_answer_can_be_let_go() -> void:
	var one := keeper.keep("one", _count)
	keeper.keep("other", _count)
	keeper.start(base)
	keeper.is_known()
	clock.advance(0)
	keeper.let_go(one)
	connection.answer(200, {"count": 1})
	assert_eq(changes, 0, "its read goes on, and nobody hears of it")
	connection.answer(200, {"count": 2})
	assert_eq(changes, 1)
	assert_true(keeper.is_known())

	keeper.outdate()
	keeper.is_known()
	clock.advance(0)
	assert_eq(_sent(), ["one", "other", "other"])


func test_says_when_the_player_has_left() -> void:
	var kept := keeper.keep("one", _count)
	var known: Array[Variant] = []
	keeper.stopped.connect(func() -> void: known.append(kept.find_state()))
	keeper.start(base)
	_ask([kept])
	connection.answer(200, {"count": 1})
	assert_eq(keeper.find_base().id, "base-1")
	assert_eq(keeper.now_ms(), base.now_ms())

	keeper.stop()
	assert_eq(known, [null])
	assert_null(keeper.find_base())


func test_a_part_without_answers_is_known_with_the_base() -> void:
	assert_false(keeper.is_known())
	keeper.start(base)
	assert_true(keeper.is_known())
	keeper.stop()
	assert_false(keeper.is_known())


## The answer can be from any moment since the read left, so the earliest is the safe one.
func test_counts_the_age_of_an_answer_from_when_the_read_left() -> void:
	var kept := keeper.keep("one", _count)
	keeper.start(base)
	var left_ms := base.now_ms()
	_ask([kept])
	clock.advance(3)
	connection.answer(200, {"count": 1})
	var count: Count = kept.ask()

	assert_eq(count.at_ms, left_ms)


func test_an_answer_it_can_not_read_changes_nothing() -> void:
	var kept := keeper.keep("one", _count)
	keeper.start(base)
	_ask([kept])
	connection.answer(200, {"count": 1})
	keeper.outdate()
	_ask([kept])
	connection.answer(200, {"count": "many"})
	assert_push_error("can't read one: count should be a number")

	_ask([kept])
	assert_eq(connection.pending_count(), 0)
	assert_eq(_count_of(kept), 1)
	assert_eq(changes, 1)
	clock.advance(1)
	_ask([kept])
	assert_eq(connection.pending_count(), 1)


func test_does_not_wait_after_a_refused_read_when_something_changed() -> void:
	var kept := keeper.keep("one", _count)
	keeper.start(base)
	_ask([kept])
	connection.answer(404, {"error": "NOT_FOUND"})
	_ask([kept])
	assert_eq(connection.pending_count(), 0)

	keeper.outdate()
	_ask([kept])
	assert_eq(connection.pending_count(), 1)


func test_a_wait_after_a_refused_read_ends_with_the_player() -> void:
	var kept := keeper.keep("one", _count)
	keeper.start(base)
	_ask([kept])
	connection.answer(404, {"error": "NOT_FOUND"})
	keeper.stop()
	keeper.start(base)
	_ask([kept])

	assert_eq(connection.pending_count(), 1)


func test_reads_nothing_more_when_an_order_came_before_the_read() -> void:
	var kept := keeper.keep("mine", _count)
	keeper.start(base)
	kept.ask()
	_order()
	connection.answer(200)
	connection.answer(200, {"count": 1})
	clock.advance(1)
	connection.answer(200, BaseViews.EMPTY)

	assert_eq(_sent(), ["do", "mine", "base-1"])


## A route that is broken takes nothing else along.
func test_the_base_is_read_after_an_order_although_the_part_can_not_be() -> void:
	keeper.keep("broken", _count)
	keeper.start(base)
	_order()
	connection.answer(200)
	connection.answer(500, {"error": "INTERNAL"})
	clock.advance(1)

	assert_eq(_sent(), ["do", "broken", "base-1"])


func test_a_read_that_an_order_gave_up_on_is_like_any_other() -> void:
	keeper.keep("broken", _count)
	keeper.start(base)
	_order()
	connection.answer(200)
	connection.answer(500, {"error": "INTERNAL"})
	clock.advance(1)
	connection.answer(200, BaseViews.EMPTY)
	connection.answer(500, {"error": "INTERNAL"})
	clock.advance(29)
	assert_eq(answers.size(), 1)

	connection.sent.clear()
	connection.answer(500, {"error": "INTERNAL"})
	@warning_ignore("missing_await")
	courier.deliver(Request.read("/background"), INF)
	assert_eq(_sent(), ["background"])


func test_a_read_for_an_order_stays_ahead_when_it_has_to_be_repeated() -> void:
	keeper.keep("mine", _count)
	keeper.start(base)
	_order()
	connection.answer(200)
	@warning_ignore("missing_await")
	courier.deliver(Request.read("/background"), INF)
	clock.advance(1)
	keeper.outdate()
	connection.answer(200, {"count": 1})
	connection.answer(200, BaseViews.EMPTY)
	connection.answer(200, {"count": 2})

	assert_eq(_sent(), ["do", "mine", "base-1", "mine", "background"])


func test_says_when_it_can_not_read_what_a_claim_gave() -> void:
	keeper.start(base)
	var claims: Array[FourXClaim] = []
	@warning_ignore("missing_await")
	_claim(claims)
	connection.answer(200, {"resources": "plenty"})
	connection.answer(200, BaseViews.EMPTY)

	assert_false(claims[0].ok)
	assert_eq(claims[0].reason, FourXResult.ANSWER_UNREADABLE)
	assert_ne(claims[0].message, "")


## Another part has asked for something before, and the order lets it wait.
func test_an_order_does_not_wait_for_reads_of_other_parts() -> void:
	keeper.keep("mine", _count)
	keeper.start(base)
	var other := PartKeeper.new(courier, clock)
	var others := [other.keep("a", _count), other.keep("b", _count)]
	other.start(base)
	_ask(others)
	_order()
	for sent: int in 4:
		connection.answer(200, BaseViews.EMPTY.merged({"count": 1}))

	assert_eq(_sent(), ["a", "do", "mine", "base-1", "b"])
	assert_eq(answers.size(), 1)


## Nobody has to tell a player twice that the server doesn't answer.
func test_an_order_that_is_not_decided_does_not_wait_for_reads() -> void:
	keeper.keep("mine", _count)
	keeper.start(base)
	_order()
	connection.answer(503, {"error": "SERVER_BUSY"}, "60")
	clock.advance(30)

	assert_eq(answers.size(), 1)
	assert_eq(answers[0].code(), "SERVER_BUSY")


func test_waits_half_a_minute_for_all_reads_after_an_order_together() -> void:
	keeper.keep("one", _count)
	keeper.keep("other", _count)
	keeper.start(base)
	_order()
	connection.answer(200)
	clock.advance(20)
	connection.answer(200, {"count": 1})
	clock.advance(9.9)
	assert_eq(answers.size(), 0)
	clock.advance(0.1)
	assert_eq(answers.size(), 1)


func test_a_part_that_follows_the_base_is_old_when_that_moves_on() -> void:
	keeper.follows_base = true
	var kept := keeper.keep("mine", _count)
	keeper.start(base)
	_ask([kept])
	connection.answer(200, {"count": 1})
	_ask([kept])
	assert_eq(_sent(), ["mine"])

	base.moved_on.emit()
	clock.advance(1)
	assert_eq(_sent(), ["mine"], "nobody has asked")
	_ask([kept])
	assert_eq(_sent(), ["mine", "mine"])


func test_a_part_does_not_follow_the_base_unless_it_says_so() -> void:
	var kept := keeper.keep("mine", _count)
	keeper.start(base)
	_ask([kept])
	connection.answer(200, {"count": 1})
	base.moved_on.emit()
	_ask([kept])

	assert_eq(_sent(), ["mine"])


func test_an_order_of_another_part_makes_it_old_too() -> void:
	var other := PartKeeper.new(courier, clock)
	other.follows_base = true
	var kept := other.keep("mine", _count)
	other.start(base)
	_ask([kept])
	connection.answer(200, {"count": 1})
	keeper.start(base)
	_order()
	connection.answer(200)
	connection.answer(200, BaseViews.EMPTY)
	_ask([kept])

	assert_eq(_sent(), ["mine", "do", "base-1", "mine"])


func test_follows_only_the_base_of_the_player_who_is_in() -> void:
	keeper.follows_base = true
	var kept := keeper.keep("mine", _count)
	keeper.start(base)
	keeper.stop()
	var next := BaseKeeper.new(courier, clock)
	next.adopt(Answer.of(200, JSON.stringify(BaseViews.EMPTY)))
	keeper.start(next)
	_ask([kept])
	connection.answer(200, {"count": 1})
	base.moved_on.emit()
	_ask([kept])

	assert_eq(_sent(), ["mine"])


func test_an_order_can_change_what_is_there() -> void:
	keeper.start(base)
	@warning_ignore("missing_await")
	keeper.give_order("thing", {"name": "Rex"}, Request.PATCH)

	assert_eq(
		[connection.sent[0].method, connection.sent[0].path], ["PATCH", "/bases/base-1/thing"]
	)
	assert_ne(connection.sent[0].key, "")


func test_an_order_can_put_something_in_the_place_of_what_is_there() -> void:
	keeper.start(base)
	@warning_ignore("missing_await")
	keeper.give_order("thing", {"text": "Hi"}, Request.PUT)

	assert_eq([connection.sent[0].method, connection.sent[0].path], ["PUT", "/bases/base-1/thing"])
	assert_ne(connection.sent[0].key, "")


func test_an_order_can_go_somewhere_else_than_under_the_base() -> void:
	keeper.start(base)
	@warning_ignore("missing_await")
	keeper.give_order("/thing", null, Request.DELETE, "")

	assert_eq([connection.sent[0].method, connection.sent[0].path], ["DELETE", "/thing"])
	assert_eq(connection.sent[0].key, "")


func test_says_that_an_order_was_decided_before_its_result() -> void:
	var told: Array[int] = []
	keeper.ordered.connect(func() -> void: told.append(answers.size()))
	keeper.start(base)
	_order()
	assert_eq(told, [])
	connection.answer(200, {})
	connection.answer(200, BaseViews.EMPTY)

	assert_eq(told, [0])
	assert_eq(answers.size(), 1)


func test_knows_when_something_was_on_the_server() -> void:
	keeper.start(base)
	var ticks_ms := clock.ticks_ms()
	var then_ms := keeper.now_ms()
	clock.advance(5)

	assert_eq(keeper.ms_at(ticks_ms), then_ms)


func test_says_how_long_until_a_moment_on_the_server() -> void:
	var moment_ms := base.now_ms() + 2500
	assert_eq(keeper.seconds_until(moment_ms), 0.0, "nobody is in")
	keeper.start(base)
	assert_eq(keeper.seconds_until(moment_ms), 2.5)
	assert_eq(keeper.seconds_until(PartState.NEVER_MS), INF)
	clock.advance(3)
	assert_eq(keeper.seconds_until(moment_ms), 0.0)


func test_a_refusal_can_say_how_it_is() -> void:
	var kept := keeper.keep("one", _count)
	kept.to_refused_state = _count_of_refusal
	keeper.start(base)
	_ask([kept])
	connection.answer(404, {"error": "NONE"})
	assert_eq(_count_of(kept), -1)
	assert_eq(changes, 1)
	clock.advance(9)
	_ask([kept])
	assert_eq(_sent().size(), 1, "it holds as long as the state says")

	clock.advance(1)
	_ask([kept])
	connection.answer(404, {"error": "OTHER"})
	assert_eq(_count_of(kept), -1, "this one says nothing")
	clock.advance(60)
	_ask([kept])
	connection.answer(200, {"count": 4})
	assert_eq(_count_of(kept), 4)


func test_waits_for_an_answer_that_is_renewed() -> void:
	var one := keeper.keep("one", _count)
	var other := keeper.keep("other", _count)
	keeper.start(base)
	_ask([one, other])
	connection.answer(200, {"count": 1})
	connection.answer(200, {"count": 1})

	var done: Array[bool] = [false]
	_renew(one, done)
	assert_false(done[0])
	connection.answer(200, {"count": 2})
	assert_true(done[0])
	assert_eq(_count_of(one), 2)
	assert_eq(_sent(), ["one", "other", "one"])

	_renew(one, done)
	clock.advance(29)
	assert_false(done[0])
	clock.advance(2)
	assert_true(done[0])


func _count(answer: JsonRecord, at_ms: int) -> Count:
	var count := Count.new()
	count.count = answer.whole_number("count")
	count.at_ms = at_ms
	return count


func _count_for_a_while(answer: JsonRecord, at_ms: int) -> Count:
	var count := _count(answer, at_ms)
	count.old_from_ms = at_ms + LIFE_MS
	return count


func _count_of_refusal(code: String, at_ms: int) -> Count:
	if code != "NONE":
		return null

	var count := Count.new()
	count.count = -1
	count.old_from_ms = at_ms + LIFE_MS
	return count


## `done` has whether it is over.
func _renew(kept: KeptAnswer, done: Array[bool]) -> void:
	done[0] = false
	@warning_ignore("missing_await")
	_wait_for(kept, done)


func _wait_for(kept: KeptAnswer, done: Array[bool]) -> void:
	await keeper.renew(kept)
	done[0] = true


func _ask(kept: Array) -> void:
	for answer: KeptAnswer in kept:
		answer.ask()
	clock.advance(0)


func _count_of(kept: KeptAnswer) -> int:
	var count: Count = kept.ask()
	return count.count


func _order() -> void:
	@warning_ignore("missing_await")
	_keep_answer()


func _claim(claims: Array[FourXClaim]) -> void:
	claims.append(await keeper.claim("claim"))


func _keep_answer() -> void:
	answers.append(await keeper.give_order("do"))


func _keep_lookup() -> void:
	answers.append(await keeper.look_up("/list"))


## The last step of every path.
func _sent() -> Array[String]:
	var ends: Array[String] = []
	for request: FourXConnection.Request in connection.sent:
		ends.append(request.path.get_file())
	return ends
