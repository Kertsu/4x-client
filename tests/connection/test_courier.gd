extends GutTest

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const Courier := preload("res://addons/4x_client/connection/courier.gd")
const HandClock := preload("res://tests/support/hand_clock.gd")
const Request := preload("res://addons/4x_client/connection/request.gd")
const ScriptedConnection := preload("res://tests/support/scripted_connection.gd")

var clock: HandClock
var connection: ScriptedConnection
var courier: Courier
## What `deliver` gave, in the order it did.
var given: Array[Answer]


## Answers at once, like a server inside the game, or not at all.
class QuickConnection:
	extends FourXConnection
	var is_silent := false
	## The server fails on this path, and only on it.
	var broken_path := ""
	var sent_paths: Array[String] = []

	func address() -> String:
		return "quick"

	func send(request: Request) -> Answer:
		sent_paths.append(request.path)
		if is_silent:
			return Answer.none()
		if request.path == broken_path:
			return Answer.of(500, JSON.stringify({"error": "INTERNAL"}))
		return Answer.of(200, JSON.stringify({"for": request.path}))


## Has "token-1", "token-2" and so on. Whatever has the code "ENDED" is for the player to solve.
class NumberedAccess:
	extends "res://addons/4x_client/connection/access.gd"
	var _count := 0

	func request_token() -> Request:
		return Request.action("/token")

	func take(answer: Answer) -> Answer:
		if not answer.is_ok():
			return answer
		_count += 1
		token = "token-%d" % _count
		return null

	func drop_token(refusal: Answer) -> Answer:
		token = ""
		return refusal if refusal.code() == "ENDED" else null


func before_each() -> void:
	clock = HandClock.new()
	connection = ScriptedConnection.new()
	courier = Courier.new(connection, clock)
	given = []
	watch_signals(courier)


func test_gives_the_answer() -> void:
	_start(Request.read("/a"))
	connection.answer(200, {"x": 1})

	assert_eq(given[0].status, 200)
	assert_eq(given[0].body, {"x": 1.0})


## An outdated server that hasn't noticed it yet: a read is asked again after a second, like when it
## refuses. What an order did there is done.
func test_asks_again_when_a_replaced_server_answers_a_read() -> void:
	courier.is_replaced = func(pack_hash: String) -> bool: return pack_hash == "old"
	_start(Request.read("/a"))
	_answer_from("old")
	assert_eq(given, [])
	assert_signal_emitted_with_parameters(courier, "pack_named", ["old", false])
	clock.advance(0.9)
	assert_eq(_sent_paths(), ["/a"])
	clock.advance(0.1)
	assert_eq(_sent_paths(), ["/a", "/a"])
	_answer_from("new")
	assert_eq(given[0].pack_hash, "new")

	_start(Request.action("/b"))
	_answer_from("old")
	assert_eq(given.size(), 2)
	var about_pack := Request.read("/c")
	about_pack.is_about_pack = true
	_start(about_pack)
	_answer_from("old")
	assert_eq(given.size(), 3)
	_start(Request.read("/d"))
	_answer_from("")
	assert_eq(given.size(), 4)
	assert_signal_emit_count(courier, "pack_named", 4)


func test_gets_a_token_first_and_sends_it_along() -> void:
	courier.access = NumberedAccess.new()
	_start(Request.read("/a"))
	assert_eq(_sent_paths(), ["/token"])
	assert_eq(connection.sent[0].token, "")

	connection.answer(200)
	connection.answer(200)
	_start(Request.read("/b"))
	assert_eq(_sent_paths(), ["/token", "/a", "/b"])
	assert_eq(connection.sent[1].token, "token-1")
	assert_eq(connection.sent[2].token, "token-1")


func test_sends_a_request_whose_token_ran_out_again_with_a_new_one() -> void:
	courier.access = NumberedAccess.new()
	_start(Request.action("/a"))
	_start(Request.action("/b"))
	connection.answer(200)
	connection.answer(401, {"error": "ACCESS_TOKEN_EXPIRED"})
	assert_eq(given.size(), 0)

	connection.answer(200)
	connection.answer(201)
	assert_eq(_sent_paths(), ["/token", "/a", "/token", "/a", "/b"])
	assert_eq(connection.sent[3].token, "token-2")
	assert_eq(_sent_keys()[1], _sent_keys()[3])
	assert_eq(given.size(), 1)
	assert_eq(given[0].status, 201)


## Else a server that takes no token at all would be asked forever.
func test_gives_up_on_a_request_that_no_new_token_helps() -> void:
	courier.access = NumberedAccess.new()
	_start(Request.action("/a"))
	for attempt: int in 3:
		assert_eq(given.size(), 0)
		connection.answer(200)
		connection.answer(401, {"error": "UNAUTHORIZED"})

	assert_eq(given[0].code(), "UNAUTHORIZED")
	assert_eq(connection.pending_count(), 0)
	assert_signal_not_emitted(courier, "access_lost")


func test_asks_for_a_token_again_until_it_is_answered() -> void:
	courier.access = NumberedAccess.new()
	_start(Request.action("/a"))
	connection.answer_nothing()
	assert_signal_emit_count(courier, "connection_lost", 1)
	clock.advance(1)
	connection.answer_nothing()
	clock.advance(2)
	connection.answer(200)
	assert_signal_emit_count(courier, "connection_restored", 1)

	connection.answer(201)
	assert_eq(_sent_paths(), ["/token", "/token", "/token", "/a"])
	assert_eq(given[0].status, 201)


func test_gives_up_while_it_waits_for_a_token() -> void:
	courier.access = NumberedAccess.new()
	_start(Request.action("/a"))
	connection.answer(503, {"error": "SERVER_BUSY"}, "3600")
	clock.advance(30)

	assert_eq(_sent_paths(), ["/token"])
	assert_eq(given[0].code(), "SERVER_BUSY")


## The answer that said so decided nothing.
func test_does_not_give_a_token_that_ran_out_as_the_reason() -> void:
	courier.access = NumberedAccess.new()
	_start(Request.action("/a"))
	connection.answer(200)
	connection.answer(401, {"error": "ACCESS_TOKEN_EXPIRED"})
	clock.advance(30)
	connection.answer_nothing()

	assert_eq(given[0].code(), FourXResult.NO_ANSWER)


func test_tells_when_the_player_is_not_let_in_any_more() -> void:
	courier.access = NumberedAccess.new()
	courier.access_lost.connect(courier.drop_everything)
	_start(Request.action("/a"))
	_start(Request.read("/b"), INF)
	connection.answer(200)
	connection.answer(401, {"error": "ENDED"})

	assert_signal_emit_count(courier, "access_lost", 1)
	assert_null(courier.access)
	assert_eq(_sent_paths(), ["/token", "/a"])
	assert_eq(given.size(), 2)
	assert_eq(given[0].code(), "ENDED")
	assert_eq(given[1].code(), "ENDED")


func test_tells_when_the_player_gets_no_token() -> void:
	courier.access = NumberedAccess.new()
	courier.access_lost.connect(courier.drop_everything)
	_start(Request.action("/a"))
	connection.answer(403, {"error": "ACCOUNT_BANNED"})

	assert_null(courier.access)
	assert_eq(_sent_paths(), ["/token"])
	assert_eq(given[0].code(), "ACCOUNT_BANNED")


func test_a_token_that_comes_after_signing_out_changes_nothing() -> void:
	var left := NumberedAccess.new()
	courier.access = left
	_start(Request.action("/a"))
	courier.access = null
	courier.drop_everything(Answer.none())
	connection.answer(200)

	assert_eq(left.token, "")
	assert_eq(_sent_paths(), ["/token"])


func test_a_refusal_that_comes_after_signing_out_changes_nothing() -> void:
	courier.access = NumberedAccess.new()
	_start(Request.action("/a"))
	connection.answer(200)

	var next := NumberedAccess.new()
	next.token = "next"
	courier.access = next
	courier.drop_everything(Answer.none())
	connection.answer(401, {"error": "ENDED"})
	assert_eq(next.token, "next")
	assert_signal_not_emitted(courier, "access_lost")


func test_a_refusal_without_anybody_signed_in_is_for_the_sender() -> void:
	_start(Request.read("/a"))
	connection.answer(401, {"error": "UNAUTHORIZED"})
	assert_eq(given[0].code(), "UNAUTHORIZED")


func test_says_when_the_request_left_and_the_answer_came() -> void:
	var sent_ms := clock.ticks_ms()
	_start(Request.read("/a"))
	clock.advance(0.25)
	connection.answer(200)

	assert_eq(given[0].sent_ticks_ms, sent_ms)
	assert_eq(given[0].received_ticks_ms, sent_ms + 250)


func test_has_one_request_on_its_way_at_a_time() -> void:
	_start(Request.action("/a"))
	_start(Request.action("/b"))
	assert_eq(_sent_paths(), ["/a"])

	connection.answer(200)
	assert_eq(_sent_paths(), ["/a", "/b"])
	assert_eq(connection.pending_count(), 1)


## Otherwise whoever waits for the newer answer gets it first, and the older one replaces it.
func test_gives_an_answer_before_the_next_request_leaves() -> void:
	var quick := QuickConnection.new()
	courier = Courier.new(quick, clock)
	quick.is_silent = true
	_start(Request.read("/read"), INF)
	quick.is_silent = false
	_start(Request.action("/action"))
	assert_eq(given.size(), 1)
	assert_eq(given[0].body, {"for": "/action"})

	clock.advance(0)
	assert_eq(given.size(), 2)
	assert_eq(given[1].body, {"for": "/read"})


func test_sends_an_action_before_a_read_that_waits() -> void:
	_start(Request.read("/on-its-way"))
	_start(Request.read("/read"))
	_start(Request.action("/action"))

	connection.answer(200)
	connection.answer(200)
	assert_eq(_sent_paths(), ["/on-its-way", "/action", "/read"])


func test_sends_a_read_that_an_order_waits_for_before_one_in_the_background() -> void:
	_start(Request.read("/on its way"))
	_start(Request.read("/background"))
	var awaited := Request.read("/awaited")
	awaited.is_awaited = true
	_start(awaited)
	_start(Request.action("/action"))
	for answer: int in 4:
		connection.answer(200)

	assert_eq(_sent_paths(), ["/on its way", "/action", "/awaited", "/background"])


## It only holds an order up once, whatever becomes of it.
func test_a_read_can_go_before_an_action_that_waits() -> void:
	var first := Request.read("/first")
	first.goes_first = true
	_start(Request.read("/a"))
	_start(Request.action("/b"))
	_start(first)
	connection.answer(200)
	assert_eq(_sent_paths(), ["/a", "/first"])
	connection.answer(500)
	clock.advance(1)
	assert_eq(_sent_paths(), ["/a", "/first", "/b"])


func test_sends_the_same_request_again_until_it_is_answered() -> void:
	_start(Request.action("/a"))
	connection.answer_nothing()
	clock.advance(1)
	connection.answer_nothing()
	clock.advance(2)
	connection.answer(201)

	assert_eq(_sent_paths(), ["/a", "/a", "/a"])
	assert_eq(_sent_keys()[0].length(), 36)
	assert_eq(_sent_keys(), [_sent_keys()[0], _sent_keys()[0], _sent_keys()[0]])
	assert_eq(given.size(), 1)


## An action that comes while a read fails isn't held up by it, however long that has gone on.
func test_an_action_does_not_wait_when_the_read_before_it_fails() -> void:
	_start(Request.read("/a"), INF)
	for seconds: int in [1, 2, 4, 8]:
		connection.answer_nothing()
		clock.advance(seconds)
	_start(Request.action("/b"))
	connection.answer_nothing()
	assert_eq(_sent_paths().slice(-1), ["/b"])

	connection.answer_nothing()
	clock.advance(1)
	assert_eq(_sent_paths().slice(-2), ["/b", "/b"])


func test_an_action_does_not_make_a_failing_token_urgent() -> void:
	courier.access = NumberedAccess.new()
	_start(Request.read("/a"), INF)
	_start(Request.action("/b"))
	connection.answer_nothing()
	connection.answer_nothing()

	assert_eq(_sent_paths(), ["/token", "/token"])


func test_a_read_that_the_server_fails_to_answer_lets_the_others_go_first() -> void:
	_start(Request.read("/broken"), INF)
	connection.answer(500, {"error": "INTERNAL"})
	_start(Request.read("/fine"), INF)

	assert_eq(_sent_paths(), ["/broken", "/fine"])


## The others say nothing about it, so it isn't tried any sooner because they work.
func test_a_read_that_keeps_failing_waits_longer_each_time_while_others_work() -> void:
	var quick := QuickConnection.new()
	quick.broken_path = "/broken"
	courier = Courier.new(quick, clock)
	_start(Request.read("/broken"), INF)
	var tried_at: Array[int] = [0]
	for tenth: int in 590:
		_start(Request.read("/fine"))
		clock.advance(0.1)
		if quick.sent_paths.count("/broken") > tried_at.size():
			tried_at.append(roundi((tenth + 1) / 10.0))

	assert_eq(tried_at, [0, 1, 3, 7, 15, 30, 45])
	assert_eq(quick.sent_paths.count("/fine"), 590)


## The server knows best when it has time again.
func test_a_read_waits_as_long_as_a_busy_server_asks_every_time() -> void:
	_start(Request.read("/a"), INF)
	for busy: int in 5:
		connection.answer(503, {"error": "SERVER_BUSY"}, "2")
		clock.advance(2)

	assert_eq(connection.sent.size(), 6)


func test_a_read_that_keeps_failing_is_tried_at_once_when_somebody_asks_for_it() -> void:
	var broken := Request.read("/broken")
	_start(broken, INF)
	connection.answer(500, {"error": "INTERNAL"})
	clock.advance(1)
	connection.answer(500, {"error": "INTERNAL"})
	courier.hurry()
	assert_eq(connection.sent.size(), 2)

	courier.hurry(broken)
	assert_eq(connection.sent.size(), 3)


## Now an order needs it, so it is as urgent as that.
func test_a_read_that_keeps_failing_no_longer_waits_when_an_order_needs_it() -> void:
	var broken := Request.read("/broken")
	_start(broken, INF)
	for seconds: int in [1, 2, 4]:
		connection.answer(500, {"error": "INTERNAL"})
		clock.advance(seconds)
	connection.answer(500, {"error": "INTERNAL"})
	broken.is_awaited = true
	_start(Request.action("/action"))
	connection.answer(200)

	assert_eq(_sent_paths().slice(-2), ["/action", "/broken"])


func test_an_action_that_keeps_failing_stays_before_the_next_one() -> void:
	_start(Request.action("/a"))
	connection.answer(500, {"error": "INTERNAL"})
	_start(Request.action("/b"))
	assert_eq(_sent_paths(), ["/a", "/a"])

	connection.answer(200)
	assert_eq(_sent_paths(), ["/a", "/a", "/b"])


## How long the connection was gone doesn't count, or the other one would wait for as long again.
func test_a_read_that_failed_through_an_outage_does_not_wait_for_a_broken_one() -> void:
	_start(Request.read("/fine"), INF)
	for seconds: int in [1, 2, 4, 8]:
		connection.answer_nothing()
		clock.advance(seconds)
	_start(Request.read("/broken"), INF)
	connection.answer_nothing()
	clock.advance(15)
	connection.answer(500, {"error": "INTERNAL"})
	clock.advance(15)

	assert_eq(_sent_paths().slice(-2), ["/broken", "/fine"])


func test_a_read_that_an_order_waits_for_stays_first_when_it_failed() -> void:
	var awaited := Request.read("/awaited")
	awaited.is_awaited = true
	_start(awaited, INF)
	connection.answer(500, {"error": "INTERNAL"})
	_start(Request.read("/background"), INF)

	assert_eq(_sent_paths(), ["/awaited", "/awaited"])


func test_a_new_action_waits_when_the_server_asks_for_it() -> void:
	_start(Request.read("/a"), INF)
	_start(Request.action("/b"))
	connection.answer(503, {"error": "SERVER_BUSY"}, "5")
	assert_eq(_sent_paths(), ["/a"])

	clock.advance(5)
	assert_eq(_sent_paths(), ["/a", "/b"])


func test_gives_every_action_its_own_key() -> void:
	_start(Request.action("/a"))
	connection.answer(201)
	_start(Request.action("/a"))

	assert_ne(_sent_keys()[0], _sent_keys()[1])


func test_waits_longer_after_every_failed_try() -> void:
	_start(Request.read("/a"), INF)

	for seconds: float in [1, 2, 4, 8, 15, 15]:
		var sent := connection.sent.size()
		connection.answer_nothing()
		clock.advance(seconds - 0.001)
		assert_eq(connection.sent.size(), sent, "still waits after %s s" % seconds)
		clock.advance(0.001)
		assert_eq(connection.sent.size(), sent + 1, "tries again after %s s" % seconds)


func test_starts_with_a_short_wait_again_after_an_answer() -> void:
	_start(Request.read("/a"))
	connection.answer_nothing()
	clock.advance(1)
	connection.answer_nothing()
	clock.advance(2)
	connection.answer(200)

	_start(Request.read("/b"))
	connection.answer_nothing()
	clock.advance(1)
	assert_eq(_sent_paths(), ["/a", "/a", "/a", "/b", "/b"])


func test_tells_once_that_the_connection_is_lost_and_once_that_it_is_back() -> void:
	_start(Request.read("/a"))
	connection.answer_nothing()
	assert_signal_emit_count(courier, "connection_lost", 1)
	assert_false(courier.is_online)

	clock.advance(1)
	connection.answer_nothing()
	assert_signal_emit_count(courier, "connection_lost", 1)
	assert_signal_not_emitted(courier, "connection_restored")

	clock.advance(2)
	connection.answer(200)
	assert_signal_emit_count(courier, "connection_restored", 1)
	assert_true(courier.is_online)


func test_tries_at_once_for_something_new_when_the_connection_was_lost() -> void:
	_start(Request.read("/a"), INF)
	connection.answer_nothing()
	_start(Request.action("/b"))

	assert_eq(_sent_paths(), ["/a", "/b"])


func test_waits_as_long_as_a_busy_server_asks() -> void:
	_start(Request.action("/a"))
	connection.answer(503, {"error": "SERVER_BUSY"}, "2")

	clock.advance(1.999)
	assert_eq(connection.sent.size(), 1)
	clock.advance(0.001)
	assert_eq(connection.sent.size(), 2)
	assert_eq(_sent_keys()[0], _sent_keys()[1])

	connection.answer(201)
	assert_eq(given[0].status, 201)


func test_does_not_bother_a_busy_server_with_something_new() -> void:
	_start(Request.action("/a"))
	connection.answer(503, {"error": "SERVER_BUSY"}, "2")
	_start(Request.action("/b"))
	courier.hurry()

	clock.advance(1.999)
	assert_eq(connection.sent.size(), 1)
	clock.advance(0.001)
	assert_eq(connection.sent.size(), 2)


func test_a_busy_server_is_not_a_lost_connection() -> void:
	_start(Request.read("/a"))
	connection.answer(503, {"error": "SERVER_BUSY"}, "2")

	assert_true(courier.is_online)
	assert_signal_not_emitted(courier, "connection_lost")


func test_waits_when_it_sends_too_much() -> void:
	_start(Request.action("/a"))
	connection.answer(429, {"error": "RATE_LIMITED"}, "5")
	assert_eq(given.size(), 0)

	clock.advance(5)
	connection.answer(201)
	assert_eq(given[0].status, 201)


## The engine also refuses with 429 for good, without saying when to try again.
func test_takes_a_429_that_names_no_time_as_a_refusal() -> void:
	_start(Request.action("/a"))
	connection.answer(429, {"error": "ANNOUNCEMENT_RATE_LIMITED"})

	assert_eq(given[0].code(), "ANNOUNCEMENT_RATE_LIMITED")


func test_sends_again_after_an_error_of_the_server() -> void:
	_start(Request.action("/a"))
	connection.answer(500, {"error": "INTERNAL"})
	clock.advance(1)
	connection.answer_text(502, "<html>Bad Gateway</html>")
	clock.advance(2)
	connection.answer(201)

	assert_eq(_sent_keys(), [_sent_keys()[0], _sent_keys()[0], _sent_keys()[0]])
	assert_eq(given[0].status, 201)
	assert_signal_not_emitted(courier, "connection_lost")


func test_does_not_send_a_refused_request_again() -> void:
	_start(Request.action("/a"))
	connection.answer(409, {"error": "QUEUE_BUSY", "message": "all queues are taken"})
	clock.advance(60)

	assert_eq(connection.sent.size(), 1)
	assert_eq(given[0].code(), "QUEUE_BUSY")
	assert_eq(given[0].message(), "all queues are taken")


func test_gives_up_on_an_action_nobody_answers() -> void:
	_start(Request.action("/a"))
	for step: int in 400:
		if connection.pending_count() > 0:
			connection.answer_nothing()
		if given.is_empty():
			clock.advance(0.1)

	assert_eq(given.size(), 1)
	assert_eq(given[0].code(), FourXResult.NO_ANSWER)
	assert_eq(connection.pending_count(), 0)
	assert_almost_eq(clock.ticks_ms() - 77_000, 30_000, 100)


func test_gives_up_on_a_busy_server_with_what_it_said() -> void:
	_start(Request.action("/a"))
	connection.answer(503, {"error": "SERVER_BUSY"}, "3600")

	clock.advance(29.9)
	assert_eq(given.size(), 0)
	clock.advance(0.1)
	assert_eq(given[0].code(), "SERVER_BUSY")


func test_gives_up_on_an_action_that_never_left() -> void:
	_start(Request.read("/a"), INF)
	_start(Request.action("/b"))
	clock.advance(30)
	connection.answer_nothing()

	assert_eq(given.size(), 1)
	assert_eq(given[0].code(), FourXResult.NO_ANSWER)
	assert_eq(_sent_paths(), ["/a"])


func test_says_that_the_server_is_busy_to_what_never_left() -> void:
	_start(Request.action("/a"))
	connection.answer(503, {"error": "SERVER_BUSY"}, "3600")
	_start(Request.action("/b"))
	clock.advance(30)

	assert_eq(_sent_paths(), ["/a"])
	assert_eq(given[0].code(), "SERVER_BUSY")
	assert_eq(given[1].code(), "SERVER_BUSY")


func test_does_not_take_the_answer_to_something_else() -> void:
	_start(Request.action("/a"))
	_start(Request.action("/b"))
	clock.advance(30)
	connection.answer(201)

	assert_eq(given[0].status, 201)
	assert_eq(given[1].code(), FourXResult.NO_ANSWER)


## Sent again a day later, an action could run twice: the engine forgets its key by then.
func test_counts_a_sleep_of_the_phone_as_time_spent() -> void:
	_start(Request.action("/a"))
	connection.answer_nothing()
	clock.sleep(3600)
	clock.advance(1)

	assert_eq(connection.sent.size(), 1)
	assert_eq(given[0].code(), FourXResult.NO_ANSWER)


func test_never_gives_up_on_a_read_in_the_background() -> void:
	_start(Request.read("/a"), INF)
	for minutes: int in 60:
		connection.answer_nothing()
		clock.advance(60)

	assert_eq(given.size(), 0)
	connection.answer(200)
	assert_eq(given.size(), 1)


func test_takes_the_page_of_a_hotel_network_as_no_answer() -> void:
	_start(Request.action("/a"), INF)
	for status: int in [200, 302, 403, 404]:
		connection.answer_text(status, "<html>Welcome! Please sign in.</html>")
		assert_false(courier.is_online)
		assert_eq(given.size(), 0, "sends again after a %d" % status)
		clock.advance(8)

	connection.answer(201)
	assert_eq(given[0].status, 201)


func test_drops_what_is_on_its_way_and_what_waits() -> void:
	_start(Request.action("/a"))
	_start(Request.read("/b"), INF)
	courier.drop_everything(Answer.none())
	assert_eq(given.size(), 2)
	assert_eq(given[0].code(), FourXResult.NO_ANSWER)

	connection.answer(201)
	clock.advance(60)
	assert_eq(_sent_paths(), ["/a"])
	assert_eq(given.size(), 2)


func test_goes_on_after_dropping_everything() -> void:
	_start(Request.action("/a"))
	courier.drop_everything(Answer.none())
	_start(Request.action("/b"))

	connection.answer(201, {"for": "a"})
	connection.answer(201, {"for": "b"})
	assert_eq(given[1].body, {"for": "b"})


## What the order before it brought is known by then. Sent again, it is still the same order.
func test_writes_the_body_of_an_order_when_it_leaves_first() -> void:
	var count: Array[int] = [0]
	var write := func() -> Dictionary:
		count[0] += 1
		return {"answers": given.size(), "written": count[0]}
	_start(Request.action("/a"))
	_start(Request.action("/b", write))
	assert_eq(count[0], 0)

	connection.answer(201)
	connection.answer_nothing()
	clock.advance(8)
	assert_eq(_sent_paths(), ["/a", "/b", "/b"])
	for sent: Request in connection.sent.slice(1):
		var body: Dictionary = sent.body
		assert_eq(body, {"answers": 1, "written": 1})


func test_every_request_says_which_app_it_is() -> void:
	courier.app = FourXApp.new(FourXApp.WEB, "1.4")
	courier.access = NumberedAccess.new()
	_start(Request.read("/a"))
	connection.answer(200)
	connection.answer(200)
	assert_eq(_sent_paths(), ["/token", "/a"])
	for request: Request in connection.sent:
		assert_eq(request.app, courier.app)


## Nothing waits, nothing is sent again, and it is told once.
func test_an_app_that_is_too_old_ends_everything() -> void:
	courier.update_required.connect(
		func(_refusal: Answer) -> void: assert_eq(given.size(), 3, "the results come first")
	)
	_start(Request.read("/a"))
	_start(Request.read("/b"))
	_start(Request.action("/c"))
	_refuse_app()
	assert_eq(_codes_given(), ["CLIENT_UPDATE_REQUIRED"] as Array[String], "of three, no other")
	assert_eq(given.size(), 3)

	clock.advance(1)
	_start(Request.read("/d"))
	_start(Request.action("/e"))
	clock.advance(60)
	assert_eq(given.size(), 5)
	assert_eq(_codes_given().size(), 1)
	assert_eq(_sent_paths(), ["/a"])
	assert_signal_emit_count(courier, "update_required", 1)
	assert_signal_not_emitted(courier, "access_lost")
	assert_true(courier.is_online)
	assert_eq(given[4].sent_ticks_ms, clock.ticks_ms() - 60_000, "it is an answer of that moment")


func test_goes_on_with_what_any_app_may_ask() -> void:
	var access := NumberedAccess.new()
	access.token = "token-0"
	courier.access = access
	var open := Request.action("/open")
	open.is_for_any_app = true
	_start(Request.action("/a"))
	_start(open)
	_refuse_app()
	assert_eq(given.size(), 1)
	assert_eq(_sent_paths(), ["/a", "/open"])
	assert_eq(access.token, "token-0")
	connection.answer(201)
	assert_eq(given[1].status, 201)


## Nobody gets in without a token, so what any app may ask ends as well.
func test_an_app_that_gets_no_token_ends_everything_too() -> void:
	courier.access = NumberedAccess.new()
	var open := Request.action("/open")
	open.is_for_any_app = true
	_start(open)
	_refuse_app()
	assert_eq(_codes_given().size(), 1)
	assert_signal_emit_count(courier, "update_required", 1)
	assert_signal_not_emitted(courier, "access_lost")

	open = Request.action("/open")
	open.is_for_any_app = true
	_start(open)
	clock.advance(60)
	assert_eq(given.size(), 2)
	assert_eq(_sent_paths(), ["/token"], "it isn't asked for again")


## The server that said it can be one that is replaced. The app is no newer all the same.
func test_no_other_server_is_asked_after_that() -> void:
	courier.is_replaced = func(_pack_hash: String) -> bool: return true
	_start(Request.read("/a"))
	var open := Request.action("/open")
	open.is_for_any_app = true
	_start(open)
	var answer := Answer.of(426, '{"error": "CLIENT_UPDATE_REQUIRED"}')
	answer.pack_hash = "old"
	connection.answer_with(answer)
	clock.advance(0)
	assert_eq(given.size(), 1)
	assert_eq(_sent_paths(), ["/a", "/open"], "and nothing waits for a second")
	assert_signal_emit_count(courier, "update_required", 1)


## The pinned engine never does this. It would still be the same news.
func test_a_second_refusal_is_no_news() -> void:
	_start(Request.read("/a"))
	_refuse_app()
	var open := Request.action("/open")
	open.is_for_any_app = true
	_start(open)
	_refuse_app()
	assert_eq(given.size(), 2)
	assert_signal_emit_count(courier, "update_required", 1)


func test_whoever_gets_a_result_can_leave() -> void:
	_start(Request.read("/a"))
	_start_and_leave(Request.read("/b"))
	_start(Request.read("/c"))
	_refuse_app()
	assert_eq(given.size(), 2, "the last one hears nothing any more")


func test_whoever_hears_that_it_is_too_old_can_leave() -> void:
	courier.update_required.connect(courier.drop_everything)
	_start(Request.read("/a"))
	_refuse_app()
	assert_eq(given[0].code(), "CLIENT_UPDATE_REQUIRED")


## A proxy has other reasons for this status.
func test_only_the_engine_can_say_that_an_app_is_too_old() -> void:
	_start(Request.read("/a"), 20)
	connection.answer_text(426, "<html>Upgrade Required</html>")
	assert_eq(given, [])
	clock.advance(1)
	connection.answer(426, {"error": "Upgrade Required"})
	assert_eq(given[0].code(), "HTTP_426")
	assert_null(courier.update_refusal)
	assert_signal_not_emitted(courier, "update_required")


func _refuse_app() -> void:
	connection.answer(426, {"error": "CLIENT_UPDATE_REQUIRED", "minVersion": "1.4"})
	clock.advance(0)


## Every one that came, once.
func _codes_given() -> Array[String]:
	var codes: Array[String] = []
	for answer: Answer in given:
		if answer.code() not in codes:
			codes.append(answer.code())
	return codes


## Delivers without waiting, so that the test can go on.
func _start(request: Request, patience_seconds: float = Courier.PATIENCE_SECONDS) -> void:
	@warning_ignore("missing_await")
	_deliver(request, patience_seconds)


func _start_and_leave(request: Request) -> void:
	@warning_ignore("missing_await")
	_deliver_and_leave(request)


func _deliver_and_leave(request: Request) -> void:
	given.append(await courier.deliver(request))
	courier.forget_everything()


func _deliver(request: Request, patience_seconds: float) -> void:
	given.append(await courier.deliver(request, patience_seconds))


func _sent_paths() -> Array[String]:
	var paths: Array[String] = []
	for request: Request in connection.sent:
		paths.append(request.path)
	return paths


func _sent_keys() -> Array[String]:
	var keys: Array[String] = []
	for request: Request in connection.sent:
		keys.append(request.key)
	return keys


func _answer_from(pack_hash: String) -> void:
	var answer := Answer.of(200, "{}")
	answer.pack_hash = pack_hash
	connection.answer_with(answer)
