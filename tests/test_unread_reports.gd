extends "support/client_test.gd"
## What is new in the inbox: hearing of a report once, and marking it as read.

const FakeBase := preload("res://addons/4x_client/fake/fake_base.gd")
const Request := preload("res://addons/4x_client/connection/request.gd")

var reports: FourXReports
## The kinds of the reports that were told.
var told: Array[String]


func before_each() -> void:
	super()
	told = []
	reports = client.reports
	reports.arrived.connect(_note_report)
	await client.sign_in()
	server.set_units("guard", 9)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	line.sent.clear()


func test_knows_nothing_until_the_server_has_answered() -> void:
	server.add_report("one")
	assert_eq(reports.unread_count(), 0)
	clock.advance(0)
	assert_eq(reports.unread_count(), 1)
	assert_eq(line.sent.size(), 1)


func test_what_was_there_at_the_first_look_is_not_told() -> void:
	server.add_report("one")
	_look()
	assert_eq(told, [])
	assert_eq([reports.unread_count(), reports.all()[0].is_read], [1, false])


func test_a_new_report_is_told_once() -> void:
	_look()
	server.add_report("one")
	_read_again()
	assert_eq(told, ["one"])
	_read_again()
	_show_for(130)
	assert_eq(told, ["one"])
	assert_eq(reports.unread_count(), 1)


func test_several_new_ones_are_told_the_oldest_first() -> void:
	server.add_report("before")
	_look()
	for kind: String in ["one", "two", "three"]:
		clock.advance(1)
		server.add_report(kind)
	_read_again()
	assert_eq(told, ["one", "two", "three"])


func test_a_report_is_told_after_the_part_has_changed() -> void:
	_look()
	server.add_report("one")
	var counts: Array[int] = []
	reports.changed.connect(func() -> void: told.append("changed"))
	reports.arrived.connect(
		func(_report: FourXReport) -> void: counts.append(reports.unread_count())
	)
	_read_again()
	assert_eq(told, ["changed", "one"])
	assert_eq(counts, [1])


## The server files it when somebody looks, with the moment at which it happened.
func test_a_report_that_is_filed_late_is_told() -> void:
	server.add_report("old")
	clock.advance(10)
	server.add_report("newest")
	_look()
	_file("late", server._now_ms() - 5_000)
	_read_again()
	assert_eq(_kinds(), ["newest", "late", "old"])
	assert_eq(told, ["late"])


func test_only_the_new_ones_are_told_when_the_inbox_is_full() -> void:
	for index: int in 50:
		server.add_report("old")
		clock.advance(1)
	_look()
	server.add_report("new")
	_read_again()
	assert_eq(reports.all().size(), 50)
	assert_eq(told, ["new"])
	assert_eq(reports.unread_count(), 50)


func test_a_march_is_told_once_after_a_sleep() -> void:
	_look()
	await client.marches.send_to_spawn("den", {"guard": 4})
	let_phone_sleep(600)
	_show_for(70)
	assert_eq(told, ["march.fought"])


func test_a_game_that_never_asks_hears_of_none() -> void:
	server.add_report("one")
	clock.advance(600)
	assert_eq(told, [])
	assert_eq(line.sent_to("/reports").size(), 0)


func test_the_reward_of_a_vip_level_counts_like_any_other() -> void:
	server.set_vip_level(1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	assert_true((await client.vip.claim()).ok)
	_look()
	assert_eq([told, reports.unread_count()], [[FourXReport.VIP_DAILY_REWARD], 1])
	assert_true((await reports.mark_read(reports.all()[0].id)).ok)
	assert_eq(reports.unread_count(), 0)


## A red dot on the main screen is enough to hear of them.
func test_counting_is_asking() -> void:
	_look()
	server.add_report("one")
	line.sent.clear()
	for time: int in 61 * 4:
		reports.unread_count()
		clock.advance(0.25)
	assert_eq(told, ["one"])
	assert_eq(line.sent_to("/reports").size(), 1)


func test_the_next_player_hears_nothing_of_the_old_inbox() -> void:
	await client.store.buy("crate-deal")
	_look()
	await reports.mark_read("purchase:crate-deal:1")
	assert_eq(reports.unread_count(), 0)

	client.sign_out()
	assert_eq(reports.unread_count(), 0)
	await client.sign_in()
	await client.store.buy("crate-deal")
	server.add_report("mine")
	_look()
	assert_eq([told, reports.unread_count()], [[], 2], "one has the same id as before")
	server.add_report("one")
	_read_again()
	assert_eq(told, ["one"])


## The mark is on its way when the player leaves. The next one has a report with the same id.
func test_a_mark_ends_with_its_player() -> void:
	await client.store.buy("crate-deal")
	_look()
	line.seconds_back = 1
	var results := _start(reports.mark_read.bind("purchase:crate-deal:1"))
	assert_eq(reports.unread_count(), 0)
	client.sign_out()
	line.seconds_back = 0
	clock.advance(1)
	assert_eq(_reasons_of(results), [FourXResult.NO_ANSWER])

	await client.sign_in()
	await client.store.buy("crate-deal")
	_look()
	assert_eq(reports.unread_count(), 1)


## The server took it, but the inbox wasn't read again before the player left.
func test_a_mark_that_worked_ends_with_its_player_too() -> void:
	await client.store.buy("crate-deal")
	_look()
	line.silent_path = "/reports"
	var results := _start(reports.mark_read.bind("purchase:crate-deal:1"))
	clock.advance(31)
	assert_eq(_reasons_of(results), [""])
	client.sign_out()
	line.silent_path = ""

	await client.sign_in()
	await client.store.buy("crate-deal")
	line.sent.clear()
	assert_true((await reports.mark_read("purchase:crate-deal:1")).ok)
	assert_eq(line.sent_to("/read").size(), 1)
	_look()
	assert_eq(reports.unread_count(), 0)


func test_signing_out_when_a_report_is_told_ends_the_telling() -> void:
	_look()
	server.add_report("one")
	clock.advance(1)
	server.add_report("two")
	reports.arrived.connect(func(_report: FourXReport) -> void: client.sign_out())
	_read_again()
	assert_eq(told, ["one"])


func test_the_reports_of_the_old_player_are_not_told_to_the_next() -> void:
	_look()
	server.add_report("one")
	clock.advance(1)
	server.add_report("two")
	reports.arrived.connect(
		func(_report: FourXReport) -> void:
			client.sign_out()
			_start(client.sign_in)
	)
	_read_again()
	assert_true(client.is_signed_in())
	assert_eq(told, ["one"])


func test_marks_one_as_read() -> void:
	var id := server.add_report("one")
	clock.advance(1)
	server.add_report("two")
	_look()
	line.sent.clear()
	assert_true((await reports.mark_read(id)).ok)
	assert_eq([reports.find(id).is_read, reports.unread_count()], [true, 1])
	assert_eq(_marked_in_requests(), [[id]])
	restart()
	await client.sign_in()
	reports = client.reports
	_look()
	assert_eq([reports.find(id).is_read, reports.unread_count()], [true, 1])


func test_what_a_game_does_to_a_report_marks_nothing() -> void:
	server.add_report("one")
	_look()
	var held := reports.all()[0]
	held.is_read = true
	assert_eq(reports.unread_count(), 1)
	await reports.mark_read(held.id)
	held.is_read = false
	assert_eq(reports.unread_count(), 0)

	reports.arrived.connect(func(report: FourXReport) -> void: report.is_read = true)
	server.add_report("two")
	_read_again()
	assert_eq(reports.unread_count(), 1)


func test_marking_shows_before_the_server_has_answered() -> void:
	var id := server.add_report("one")
	_look()
	line.seconds_back = 1
	var changes: Array[int] = [0]
	reports.changed.connect(func() -> void: changes[0] += 1)
	var results := _start(reports.mark_read.bind(id))
	assert_eq([reports.unread_count(), reports.find(id).is_read], [0, true])
	assert_true(reports.all()[0].is_read)
	assert_eq(changes, [1])
	assert_eq(results, [])

	_show_for(5)
	assert_eq(_reasons_of(results), [""])
	assert_eq(reports.unread_count(), 0)


## The read left first, so its answer still has the report as new.
func test_a_mark_holds_when_a_read_brings_the_older_state() -> void:
	var id := server.add_report("one")
	_look()
	clock.advance(61)
	line.sent.clear()
	line.seconds_back = 1
	reports.all()
	clock.advance(0.5)
	assert_eq(line.sent_to("/reports").size(), 1)
	assert_true(line.is_waiting())
	var results := _start(reports.mark_read.bind(id))
	for time: int in 40:
		assert_eq(reports.unread_count(), 0)
		clock.advance(0.25)
	assert_eq(_reasons_of(results), [""])


func test_a_mark_survives_a_lost_answer() -> void:
	var id := server.add_report("one")
	_look()
	line.sent.clear()
	line.lost_answers = 1
	var results := _start(reports.mark_read.bind(id))
	_expect_all_read_for(10)
	assert_eq(_reasons_of(results), [""])
	var sent := line.sent_to("/read")
	assert_eq([sent.size(), sent[0].key], [2, sent[1].key])


func test_a_mark_survives_a_short_loss_of_the_connection() -> void:
	var id := server.add_report("one")
	_look()
	line.is_cut = true
	var results := _start(reports.mark_read.bind(id))
	_expect_all_read_for(5)
	line.is_cut = false
	_expect_all_read_for(20)
	assert_eq(_reasons_of(results), [""])


## The server never got it.
func test_the_truth_comes_back_after_a_long_loss() -> void:
	var id := server.add_report("one")
	_look()
	line.is_cut = true
	var results := _start(reports.mark_read.bind(id))
	clock.advance(29)
	assert_eq(reports.unread_count(), 0)
	var changes: Array[int] = [0]
	reports.changed.connect(func() -> void: changes[0] += 1)
	clock.advance(2)
	assert_eq(_reasons_of(results), [FourXResult.NO_ANSWER])
	assert_eq([reports.unread_count(), changes], [1, [1]])
	line.is_cut = false
	_show_for(20)
	assert_eq(reports.unread_count(), 1)


## The server took it, and the client learns that only once it can read again.
func test_a_mark_without_an_answer_may_have_worked() -> void:
	var id := server.add_report("one")
	_look()
	line.lost_answers = 1000
	var results := _start(reports.mark_read.bind(id))
	clock.advance(31)
	assert_eq(_reasons_of(results), [FourXResult.NO_ANSWER])
	assert_eq(reports.unread_count(), 1)
	line.lost_answers = 0
	_show_for(20)
	assert_eq(reports.unread_count(), 0)


## The mark was answered, and nothing after it. The inbox from before it still has the report as
## new.
func test_a_mark_holds_until_the_inbox_was_read_after_it() -> void:
	var id := server.add_report("one")
	_look()
	line.seconds_back = 1
	var results := _start(reports.mark_read.bind(id))
	clock.advance(0.5)
	line.silent_path = "/reports"
	_expect_all_read_for(60)
	assert_eq(_reasons_of(results), [""])
	line.silent_path = ""
	line.seconds_back = 0
	_expect_all_read_for(60)


func test_a_refused_mark_is_taken_back() -> void:
	var id := server.add_report("one")
	_look()
	server.refuse_next_order("MADE_UP")
	var changes: Array[int] = [0]
	reports.changed.connect(func() -> void: changes[0] += 1)
	var result := await reports.mark_read(id)
	assert_eq(result.reason, "MADE_UP")
	assert_eq([reports.unread_count(), reports.find(id).is_read], [1, false])
	assert_gt(changes[0], 1, "it shows, and is taken back")
	assert_true((await reports.mark_read(id)).ok)
	assert_eq(reports.unread_count(), 0)


func test_nothing_is_sent_for_what_is_read_already() -> void:
	var id := server.add_report("one")
	_look()
	await reports.mark_read(id)
	line.sent.clear()
	var changes: Array[int] = [0]
	reports.changed.connect(func() -> void: changes[0] += 1)
	assert_true((await reports.mark_read(id)).ok)
	assert_true((await reports.mark_all_read()).ok)
	assert_eq([line.sent_to("/read").size(), changes], [0, [0]])


## A second tap, and a button for all of them right after the one for a single report.
func test_what_is_on_its_way_is_not_sent_again() -> void:
	var id := server.add_report("one")
	clock.advance(1)
	var other_id := server.add_report("two")
	_look()
	line.sent.clear()
	line.seconds_back = 1
	server.refuse_next_order("MADE_UP")
	var first := _start(reports.mark_read.bind(id))
	var second := _start(reports.mark_read.bind(id))
	var all := _start(reports.mark_all_read)
	assert_eq(reports.unread_count(), 0)
	_show_for(10)
	assert_eq(_marked_in_requests(), [[id], [other_id, id]])
	assert_eq(_reasons_of(first), ["MADE_UP"])
	assert_eq(_reasons_of(second), ["MADE_UP"])
	assert_eq(_reasons_of(all), [""], "it marked both itself")
	assert_eq(reports.unread_count(), 0)


func test_waiting_for_several_marks_gives_the_one_that_failed() -> void:
	var id := server.add_report("one")
	clock.advance(1)
	var other_id := server.add_report("two")
	_look()
	line.seconds_back = 1
	server.refuse_next_order("MADE_UP")
	for each: String in [other_id, id]:
		_start(reports.mark_read.bind(each))
	line.sent.clear()
	var all := _start(reports.mark_all_read)
	_show_for(10)
	assert_eq(_marked_in_requests(), [[id]], "the other one left before that")
	assert_eq(_reasons_of(all), ["MADE_UP"])
	assert_eq(reports.unread_count(), 1)


## The first mark runs out of time a second later, and the line is back soon after that.
func test_every_call_is_tried_for_half_a_minute() -> void:
	var id := server.add_report("one")
	_look()
	line.is_cut = true
	var first := _start(reports.mark_read.bind(id))
	clock.advance(29)
	var second := _start(reports.mark_read.bind(id))
	clock.advance(2)
	assert_eq([_reasons_of(first), second.size()], [[FourXResult.NO_ANSWER], 0])
	assert_eq(reports.unread_count(), 0)
	line.is_cut = false
	_expect_all_read_for(30)
	assert_eq(_reasons_of(second), [""])


func test_marking_all_takes_what_is_on_its_way_along() -> void:
	var id := server.add_report("one")
	server.add_report("two")
	_look()
	line.is_cut = true
	var one := _start(reports.mark_read.bind(id))
	clock.advance(29)
	var all := _start(reports.mark_all_read)
	clock.advance(2)
	line.is_cut = false
	_expect_all_read_for(30)
	assert_eq([_reasons_of(one), _reasons_of(all)], [[FourXResult.NO_ANSWER], [""]])


## The oldest mark ends first, whatever place its report has.
func test_a_call_that_waits_for_several_marks_goes_on_with_the_first_that_ends() -> void:
	var id := server.add_report("one")
	clock.advance(1)
	var other_id := server.add_report("two")
	_look()
	line.is_cut = true
	_start(reports.mark_read.bind(id))
	clock.advance(20)
	_start(reports.mark_read.bind(other_id))
	clock.advance(5)
	var all := _start(reports.mark_all_read)
	_expect_all_read_for(6)
	line.is_cut = false
	line.silent_path = "/reports"
	_expect_all_read_for(40)
	line.silent_path = ""
	_expect_all_read_for(40)
	assert_eq(_reasons_of(all), [""])


## Its time was over while the phone slept. It ends then, like every other order.
func test_a_sleep_does_not_start_a_mark_again() -> void:
	var id := server.add_report("one")
	_look()
	line.is_cut = true
	line.sent.clear()
	var results := _start(reports.mark_read.bind(id))
	clock.sleep(600)
	clock.advance(10)
	assert_eq(_reasons_of(results), [FourXResult.NO_ANSWER])
	var keys := {}
	for request: Request in line.sent_to("/read"):
		keys[request.key] = true
	assert_eq(keys.size(), 1)


## A screen that marks all whenever it is drawn.
func test_many_calls_without_a_connection_send_one_at_a_time() -> void:
	server.add_report("one")
	_look()
	line.is_cut = true
	var results: Array[FourXResult] = []
	for time: int in 100:
		@warning_ignore("missing_await")
		_keep_result(reports.mark_all_read, results)
		clock.advance(0.25)
	clock.advance(10)
	assert_eq(results.size(), 1)
	clock.advance(26)
	assert_eq(results.size(), 100)
	var keys := {}
	for request: Request in line.sent_to("/read"):
		keys[request.key] = true
	assert_eq(keys.size(), 2)


## Whoever waits for the mark of the player before must not mark anything for the next one.
func test_a_second_call_ends_with_its_player_too() -> void:
	await client.store.buy("crate-deal")
	_look()
	line.is_cut = true
	var results := _start(reports.mark_all_read)
	var more := _start(reports.mark_all_read)
	line.is_cut = false
	line.sent.clear()
	# This hears that the mark is gone, and lets the next player in before the second call goes on.
	reports.changed.connect(
		func() -> void:
			if not client.is_signed_in():
				_start(client.sign_in)
	)
	client.sign_out()
	assert_true(client.is_signed_in())
	assert_eq([_reasons_of(results), _reasons_of(more)], [["NO_ANSWER"], ["NO_ANSWER"]])
	_show_for(5)
	assert_eq(line.sent_to("/read").size(), 0)


func test_marking_all_twice_sends_one_request() -> void:
	server.add_report("one")
	server.add_report("two")
	_look()
	line.sent.clear()
	line.seconds_back = 1
	var first := _start(reports.mark_all_read)
	var second := _start(reports.mark_all_read)
	_show_for(10)
	assert_eq(line.sent_to("/read").size(), 1)
	assert_eq([_reasons_of(first), _reasons_of(second)], [[""], [""]])


## A game that marks what it shows, whenever there is something to redraw.
func test_marking_when_the_part_changes_ends() -> void:
	server.add_report("one")
	reports.changed.connect(reports.mark_all_read)
	_look()
	clock.advance(1)
	assert_eq([reports.unread_count(), line.sent_to("/read").size()], [0, 1])


func test_marks_all_that_are_there() -> void:
	server.add_report("one")
	clock.advance(1)
	server.add_report("two")
	_look()
	assert_true((await reports.mark_all_read()).ok)
	assert_eq(reports.unread_count(), 0)


## The player has never seen it, so it stays new.
func test_marking_all_leaves_out_what_came_in_just_then() -> void:
	server.add_report("one")
	_look()
	clock.advance(1)
	server.add_report("two")
	assert_true((await reports.mark_all_read()).ok)
	assert_eq(told, ["two"])
	assert_eq([reports.unread_count(), reports.all()[0].is_read], [1, false])


func test_marking_all_of_an_inbox_it_has_not_read_marks_nothing() -> void:
	server.add_report("one")
	assert_true((await reports.mark_all_read()).ok)
	assert_eq(line.sent.size(), 0)
	_look()
	assert_eq(reports.unread_count(), 1)


## The game shows the fight itself, and the client hasn't read the report yet.
func test_the_report_of_a_march_can_be_marked_when_it_returns() -> void:
	_look()
	var results: Array[FourXResult] = []
	var were_read: Array[bool] = []
	reports.arrived.connect(func(report: FourXReport) -> void: were_read.append(report.is_read))
	client.marches.returned.connect(
		func(march: FourXMarch) -> void:
			assert_null(reports.find(march.id))
			results.append(await reports.mark_read(march.id))
	)
	await client.marches.send_to_spawn("den", {"guard": 4})
	for time: int in 40:
		assert_eq(reports.unread_count(), 0)
		clock.advance(0.25)
	assert_eq(_reasons_of(results), [""])
	assert_eq([reports.all().size(), reports.all()[0].is_read], [1, true])
	assert_eq([told, were_read], [["march.fought"], [true]])


## The march comes home after the server has looked, and before the client reads the inbox again.
func test_a_mark_that_was_a_moment_too_early_does_not_last() -> void:
	_look()
	await client.marches.send_to_spawn("den", {"guard": 4})
	var march := client.marches.all()[0]
	clock.advance(5.5)
	line.seconds_back = 1
	var were_read: Array[bool] = []
	reports.arrived.connect(func(report: FourXReport) -> void: were_read.append(report.is_read))
	var results := _start(reports.mark_read.bind(march.id))
	_show_for(5)
	assert_eq([_reasons_of(results), reports.all().size()], [[""], 1])
	assert_eq(were_read, [true], "like in the inbox at that moment")
	_show_for(65)
	assert_eq(reports.unread_count(), 1)


## The server has no report with this id yet, so it doesn't note anything.
func test_a_mark_before_the_report_is_there_does_not_last() -> void:
	_look()
	await client.marches.send_to_spawn("den", {"guard": 4})
	var march := client.marches.all()[0]
	assert_true((await reports.mark_read(march.id)).ok)
	_show_for(10)
	assert_eq([reports.find(march.id).is_read, reports.unread_count()], [false, 1])


func test_an_id_that_is_not_there_is_no_failure() -> void:
	server.add_report("one")
	_look()
	assert_true((await reports.mark_read("nobody's")).ok)
	assert_eq(reports.unread_count(), 1)
	assert_eq((await reports.mark_read("")).reason, "BAD_REQUEST")


func test_marks_nothing_without_a_player() -> void:
	client.sign_out()
	assert_eq((await reports.mark_read("one")).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq((await reports.mark_all_read()).reason, FourXResult.NOT_SIGNED_IN)


func test_a_freed_client_leaves_nothing_behind() -> void:
	var id := server.add_report("one")
	clock.advance(1)
	server.add_report("two")
	_look()
	await reports.mark_read(id)
	# One on its way, and a call that waits for it.
	line.is_cut = true
	_start(reports.mark_all_read)
	_start(reports.mark_all_read)
	clock.advance(5)
	var held: Array[WeakRef] = [weakref(reports), weakref(reports._marks)]
	reports = null
	client.free()
	for each: WeakRef in held:
		assert_true(each.get_ref() == null)
	client = make_client()


func _note_report(report: FourXReport) -> void:
	told.append(report.kind)


## Puts a report into the inbox that happened at another moment than now.
func _file(kind: String, at_ms: int) -> void:
	server._change(func(base: FakeBase) -> void: base.reports.file(kind, kind, at_ms, {}))


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	reports.all()
	clock.advance(0)


func _read_again() -> void:
	clock.advance(61)
	_look()


## A screen that asks four times a second.
func _show_for(seconds: float) -> void:
	for time: int in int(seconds * 4):
		reports.all()
		clock.advance(0.25)


func _expect_all_read_for(seconds: float) -> void:
	for time: int in int(seconds * 4):
		assert_eq(reports.unread_count(), 0)
		clock.advance(0.25)


func _kinds() -> Array:
	return reports.all().map(func(report: FourXReport) -> String: return report.kind)


## Starts an order without waiting for its result, which will be in what this gives.
func _start(order: Callable) -> Array[FourXResult]:
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_keep_result(order, results)
	return results


func _keep_result(order: Callable, results: Array[FourXResult]) -> void:
	results.append(await order.call())


func _reasons_of(results: Array[FourXResult]) -> Array:
	return results.map(func(result: FourXResult) -> String: return result.reason)


## The ids in every request that marks some.
func _marked_in_requests() -> Array:
	return line.sent_to("/read").map(func(request: Request) -> Array: return request.body.ids)
