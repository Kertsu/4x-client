extends "support/client_test.gd"
## Asking to join an alliance, who asks to join the player's, and what is read for both.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_UNTIL_OLD := 10
const SECONDS_UNTIL_PROFILE_IS_OLD := 300

var alliance: FourXAlliances
var results: Array[FourXResult]


## With room for many players, and for two in an alliance.
func pack_folder() -> String:
	return "res://tests/content_with_room"


func before_each() -> void:
	super()
	results = []
	alliance = client.alliance
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_reads_no_requests_for_a_game_that_never_asks() -> void:
	var ids := await _found_with(["Ada"])
	await alliance.approve(ids[0])
	_play(60, func() -> void: alliance.mine())

	assert_eq(line.sent_to("/alliance/requests"), [])
	assert_eq(line.sent_to("/profile"), [])


func test_a_player_in_no_alliance_has_no_requests() -> void:
	_play(60, func() -> void: assert_eq(alliance.requests(), []))

	assert_eq(line.sent_to("/alliance/requests"), [])


func test_the_names_come_one_after_the_other() -> void:
	var ids := await _found_with(["Ada", "Bob", "Cleo"])
	server.set_profile(ids[1], "default", "", "Hi")
	line.sent.clear()
	assert_eq(alliance.requests(), [])
	assert_eq(line.sent, [], "a question sends nothing right away")

	clock.advance(0)
	assert_eq(_names(), ["", "", ""])
	assert_eq(_asking(), ids)
	clock.advance(0)
	assert_eq(_names(), ["Ada", "", ""])
	clock.advance(0.09)
	assert_eq(_names(), ["Ada", "", ""], "it leaves some of the line to the others")
	clock.advance(0.01)
	assert_eq(_names(), ["Ada", "Bob", ""])
	clock.advance(0.1)
	assert_eq(_names(), ["Ada", "Bob", "Cleo"])
	assert_eq([alliance.requests()[1].avatar, alliance.requests()[1].motto], ["default", "Hi"])
	assert_eq(line.sent.size(), 4)


## A game that only draws when something has changed gets there too.
func test_tells_of_every_name() -> void:
	await _found_with(["Ada", "Bob"])
	var told: Array[Array] = []
	alliance.changed.connect(func() -> void: told.append(_names()))
	alliance.requests()
	clock.advance(1)

	assert_eq(told, [["", ""], ["Ada", ""], ["Ada", "Bob"]])


func test_reads_the_list_again_and_the_names_seldom() -> void:
	await _found_with(["Ada", "Bob"])
	_play(2, alliance.requests)
	line.sent.clear()
	_play(SECONDS_UNTIL_OLD * 6, alliance.requests)
	assert_between(line.sent_to("/alliance/requests").size(), 5, 6)
	assert_eq(line.sent_to("/profile"), [])

	_play(SECONDS_UNTIL_PROFILE_IS_OLD, alliance.requests)
	assert_eq(line.sent_to("/profile").size(), 2)


func test_reads_nothing_when_nobody_asks_any_more() -> void:
	await _found_with(["Ada"])
	_play(2, alliance.requests)
	line.sent.clear()
	clock.advance(1000)
	assert_eq(line.sent, [])


func test_reads_no_more_names_when_nobody_asks_any_more() -> void:
	await _found_with(["Ada", "Bob", "Cleo"])
	alliance.requests()
	clock.advance(0)
	alliance.requests()
	clock.advance(1000)

	assert_eq(line.sent_to("/profile").size(), 1)


func test_sees_who_comes_and_goes() -> void:
	var ids := await _found_with(["Ada"])
	_play(1, alliance.requests)
	server.set_alliance(ids[0], server.add_alliance(ids[0], "Other", "OTH"))
	var bob := server.add_player("Bob")
	server.add_join_request(bob, alliance.mine().id)
	_play(SECONDS_UNTIL_OLD + 1, alliance.requests)

	assert_eq(_names(), ["Bob"])
	assert_eq(alliance._requests._profiles.base_ids(), [bob], "nobody else is kept")


## The profile of somebody who is still there isn't needed for the result.
func test_an_order_reads_no_names() -> void:
	var ids := await _found_with(["Ada", "Bob"])
	_play(2, alliance.requests)
	line.sent.clear()
	assert_true((await alliance.approve(ids[0])).ok)

	assert_eq(_names(), ["Bob"])
	assert_eq(line.sent_to("/profile"), [])
	assert_eq(line.sent.size(), 4)


func test_a_new_picture_of_the_player_reads_no_names() -> void:
	await _found_with(["Ada", "Bob"])
	_play(2, alliance.requests)
	line.sent.clear()
	await client.profile.set_avatar("default")
	_play(5, alliance.requests)

	for request: RequestScript in line.sent_to("/profile"):
		assert_string_contains(request.path, _own_id())


func test_tells_nobody_from_not_known() -> void:
	assert_false(alliance.are_requests_known())
	await _found_with([])
	assert_false(alliance.are_requests_known())
	clock.advance(0)
	assert_true(alliance.are_requests_known())
	assert_eq(alliance.requests(), [])

	await alliance.leave()
	assert_false(alliance.are_requests_known())


func test_a_name_that_can_not_be_read_holds_up_nobody() -> void:
	var ids := await _found_with(["Ada", "Bob", "Cleo"])
	line.switch_to(WithoutProfile.new(server, ids[0], 500))
	_play(8, alliance.requests)

	assert_eq(_names(), ["", "Bob", "Cleo"])


func test_a_name_that_is_refused_is_tried_less_and_less() -> void:
	var ids := await _found_with(["Ada", "Bob"])
	line.switch_to(WithoutProfile.new(server, ids[0], 404))
	line.sent.clear()
	_play(60, alliance.requests)

	assert_eq(_names(), ["", "Bob"])
	assert_between(line.sent_to("%s/profile" % ids[0]).size(), 3, 10)


func test_hears_of_being_let_in_without_an_order() -> void:
	var hall := await _ask_ada()
	server.set_alliance(_own_id(), hall)
	var told: Array[Array] = []
	alliance.changed.connect(
		func() -> void: told.append([alliance.asked(), alliance.mine() != null])
	)
	_play(SECONDS_UNTIL_OLD + 0.5, alliance.asked)

	assert_eq(told, [["", true]])
	assert_true(alliance.is_ally(alliance.mine().leader_id))


func test_the_inbox_tells_who_was_put_into_the_alliance() -> void:
	var ada := server.add_player("Ada")
	var bob := server.add_player("Bob")
	var hall := server.add_alliance(ada, "The Hall", "HALL")
	server.set_alliance(bob, hall)
	server.set_alliance(bob, "")
	assert_eq(_newcomers(), [], "only whoever is in it by then hears of it")

	server.set_alliance(_own_id(), hall)
	server.set_alliance(ada, "")
	server.skip(1)
	server.set_alliance(bob, hall)
	assert_eq(_newcomers(), [bob, _own_id()])
	server.set_alliance(_own_id(), "")
	server.add_alliance(_own_id(), "Other", "OTH")
	assert_eq(_newcomers(), [bob, _own_id()], "nobody joins whoever founds one")


## The player's own order files a report, so the next question reads it, long before the minute.
func test_reads_the_report_right_after_letting_somebody_in() -> void:
	var ids := await _found_with(["Ada"])
	assert_eq(_newcomers(), [])
	assert_true((await alliance.approve(ids[0])).ok)
	assert_eq(client.reports.all(), [])
	clock.advance(0)
	assert_eq(client.reports.all().size(), 1)
	assert_eq(client.reports.unread_count(), 1)


func test_hears_of_being_turned_away() -> void:
	await _ask_ada()
	server._alliances.take_back(_own_id())
	var told: Array[Array] = []
	alliance.changed.connect(
		func() -> void: told.append([alliance.asked(), alliance.mine() != null])
	)
	_play(SECONDS_UNTIL_OLD + 0.5, alliance.asked)

	assert_eq(told, [["", false]])


func test_reads_often_only_while_waiting() -> void:
	await _ask_ada()
	line.sent.clear()
	_play(60, alliance.asked)
	assert_between(line.sent_to("/alliance").size(), 5, 6)

	await alliance.cancel_request()
	line.sent.clear()
	_play(60, alliance.asked)
	assert_between(line.sent_to("/alliance").size(), 1, 2)


## The piece of the map was read just before, and would be good for 10 seconds.
func test_the_map_shows_the_new_tag_right_after_being_let_in() -> void:
	var hall := await _ask_ada()
	clock.advance(SECONDS_UNTIL_OLD - 1)
	client.map.is_known()
	clock.advance(1)
	server.set_alliance(_own_id(), hall)
	alliance.asked()
	clock.advance(0.1)
	client.map.is_known()
	clock.advance(0.5)

	assert_eq(client.map.bases_in(client.map.home())[0].alliance_tag, "HALL")


func test_the_map_is_read_again_when_somebody_else_was_let_in() -> void:
	await _found_with([])
	var ada := server.add_player("Ada")
	var everywhere := Rect2i(Vector2i.ZERO, client.map.size())
	clock.advance(29)
	client.map.is_known(everywhere)
	clock.advance(0.5)
	client.map.is_known(everywhere)
	server.set_alliance(ada, alliance.mine().id)
	clock.advance(0.5)
	alliance.mine()
	clock.advance(0.1)
	client.map.is_known(everywhere)
	clock.advance(0.5)

	var tags := client.map.bases_in(everywhere).map(
		func(base: FourXMapBase) -> String: return base.alliance_tag
	)
	assert_eq(tags, ["HALL", "HALL"])


func test_the_map_is_not_read_again_when_nobody_came_or_went() -> void:
	await _ask_ada()
	clock.advance(SECONDS_UNTIL_OLD - 1)
	client.map.is_known()
	clock.advance(1)
	line.sent.clear()
	alliance.asked()
	clock.advance(0.1)
	client.map.is_known()
	clock.advance(0.5)

	assert_eq(line.sent.size(), 1, "only the alliance")


func test_leaving_ends_the_requests() -> void:
	await _found_with(["Ada"])
	_play(1, alliance.requests)
	await alliance.leave()
	line.sent.clear()
	_play(60, func() -> void: assert_eq(alliance.requests(), []))

	assert_eq(line.sent_to("/alliance/requests"), [])
	assert_eq(alliance._keeper._answers.size(), 1, "only the membership is left")


## The list is refused before the alliance itself is old.
func test_hears_early_of_being_put_out() -> void:
	await _found_with(["Ada"])
	_play(1, alliance.requests)
	server.set_alliance(_own_id(), "")
	_play(SECONDS_UNTIL_OLD + 1, alliance.requests)

	assert_null(alliance.mine())


func test_requests_are_not_left_to_the_next_player() -> void:
	await _found_with(["Ada"])
	_play(1, alliance.requests)
	client.sign_out()
	assert_eq(alliance.requests(), [])
	assert_eq(alliance._keeper._answers.size(), 1, "only the membership is left")
	await client.sign_in()
	_look()
	assert_eq(alliance.requests(), [])
	await _found_with(["Bob"], "Two", "TWO")
	_play(1, alliance.requests)

	assert_eq(_names(), ["Bob"])


func test_a_question_is_not_left_to_the_next_player() -> void:
	await _ask_ada()
	assert_ne(alliance.asked(), "")
	client.sign_out()
	assert_eq(alliance.asked(), "")


## The first answer about the next player tells nothing new about the last one.
func test_the_map_is_not_read_twice_for_the_next_player() -> void:
	await _found_with([])
	client.sign_out()
	await client.sign_in()
	client.map.is_known()
	clock.advance(1)
	line.sent.clear()
	_look()
	client.map.is_known()
	clock.advance(1)

	assert_eq(line.sent.size(), 1, "only the alliance")


func test_stays_known_while_requests_are_read() -> void:
	await _found_with(["Ada"])
	line.is_cut = true
	alliance.requests()
	clock.advance(0)

	assert_true(alliance.is_known())


func test_says_when_the_alliance_is_full() -> void:
	var ids := await _found_with(["Ada", "Bob"])
	assert_eq(alliance.missing_for_approving(), [])
	await alliance.approve(ids[0])

	var missing := alliance.missing_for_approving()[0]
	assert_eq([missing.reason, missing.needed, missing.available], ["ALLIANCE_FULL", 2, 2])


func test_asking_is_not_possible_for_a_while_after_leaving() -> void:
	await _found_with([])
	assert_eq(reasons(alliance.missing_for_asking()), ["ALREADY_IN_ALLIANCE"])
	await alliance.leave()
	assert_eq(reasons(alliance.missing_for_asking()), ["ALLIANCE_COOLDOWN"])
	clock.advance(20)
	assert_eq(alliance.missing_for_asking(), [])


func test_a_refusal_for_too_little_power_reaches_the_game() -> void:
	await _ask_ada()
	var asked := alliance.asked()
	var other := server.add_alliance(server.add_player("Bob"), "The Strong", "STR")
	server.refuse_next_order("REQUIREMENTS_NOT_MET")
	assert_eq((await alliance.ask_to_join(other)).reason, "REQUIREMENTS_NOT_MET")
	_look()

	assert_eq(alliance.asked(), asked, "the first request still waits")


func test_taking_back_is_a_delete_with_a_key() -> void:
	await _ask_ada()
	assert_true((await alliance.cancel_request()).ok)

	var sent := line.sent_to("/alliance/request")[-1]
	assert_eq([sent.method, sent.body], [RequestScript.DELETE, null])
	assert_ne(sent.key, "")
	assert_eq(alliance.asked(), "")


func test_looks_up_any_alliance() -> void:
	var ada := server.add_player("Ada")
	var hall := server.add_alliance(ada, "The Hall", "HALL", "Come in")
	var lookup := await alliance.look_up(hall)

	assert_true(lookup.ok)
	assert_eq([lookup.alliance.name, lookup.alliance.description], ["The Hall", "Come in"])
	assert_eq(lookup.alliance.members[0].name, "Ada")
	assert_eq(line.sent.size(), 1)


func test_a_lookup_can_fail() -> void:
	line.switch_to(WithoutProfile.new(server, "", 200))
	var lookup := await alliance.look_up("anything")
	assert_eq([lookup.ok, lookup.reason], [false, FourXResult.ANSWER_UNREADABLE])
	assert_null(lookup.alliance)

	line.is_cut = true
	_start(alliance.look_up.bind("anything"))
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	_start(alliance.look_up.bind("anything"))
	client.sign_out()
	assert_eq(results[1].reason, FourXResult.NO_ANSWER)


func test_passes_on_any_refusal() -> void:
	for order: Callable in _orders():
		server.refuse_next_order("RANK_FULL")
		var result: FourXResult = await order.call()
		assert_eq([result.reason, result.message], ["RANK_FULL", "refused on request"])


func test_needs_a_player() -> void:
	client.sign_out()
	line.sent.clear()
	for order: Callable in _orders() + [alliance.look_up.bind("a")]:
		var result: FourXResult = await order.call()
		assert_eq(result.reason, FourXResult.NOT_SIGNED_IN)

	assert_eq(reasons(alliance.missing_for_asking()), [FourXResult.NOT_SIGNED_IN])
	assert_eq(reasons(alliance.missing_for_approving()), [FourXResult.NOT_SIGNED_IN])
	assert_eq([alliance.asked(), alliance.requests()], ["", []])
	assert_eq(line.sent, [])


func test_a_freed_client_leaves_no_requests_behind() -> void:
	await _found_with(["Ada"])
	_play(1, alliance.requests)
	var requests := _hold_requests_weakly()
	alliance = null
	client.free()

	assert_true(requests.get_ref() == null)


## A server that has nothing to say about a base, or about an alliance.
class WithoutProfile:
	extends FourXConnection
	var _server: FourXConnection
	var _base_id: String
	var _status: int

	func _init(server: FourXConnection, base_id: String, status: int) -> void:
		_server = server
		_base_id = base_id
		_status = status

	func address() -> String:
		return _server.address()

	func send(request: Request) -> Answer:
		if request.path.ends_with("%s/profile" % _base_id) or "/alliances/" in request.path:
			return Answer.of(_status, "{}")
		return await _server.send(request)


func _orders() -> Array[Callable]:
	return [
		alliance.ask_to_join.bind("a"),
		alliance.cancel_request,
		alliance.approve.bind("a"),
		alliance.reject.bind("a"),
	]


## The player leads an alliance that these ask to join, one second after the other. Gives their ids.
func _found_with(
	names: Array[String], alliance_name: String = "The Hall", tag: String = "HALL"
) -> Array[String]:
	assert_true((await alliance.found(alliance_name, tag)).ok)
	var ids: Array[String] = []
	for each: String in names:
		ids.append(server.add_player(each))
		server.add_join_request(ids[-1], alliance.mine().id)
		clock.advance(1)
	return ids


## The player asks to join Ada's alliance. Gives its id.
func _ask_ada() -> String:
	var hall := server.add_alliance(server.add_player("Ada"), "The Hall", "HALL")
	assert_true((await alliance.ask_to_join(hall)).ok)
	return hall


## Asks four times a second, like a screen.
func _play(seconds: float, question: Callable) -> void:
	for step: int in int(seconds * 4):
		question.call()
		clock.advance(0.25)


func _look() -> void:
	alliance.is_known()
	clock.advance(0)


func _own_id() -> String:
	return sessions.find_session("line").base_id


## Whom the reports in the inbox are about, the newest first.
func _newcomers() -> Array[String]:
	client.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	client.reports.all()
	clock.advance(0)
	var ids: Array[String] = []
	for report: FourXReport in client.reports.all():
		ids.append(str(report.payload.baseId))
	return ids


## In a function of its own, because a local variable would hold them until the test ends.
func _hold_requests_weakly() -> WeakRef:
	return weakref(alliance._requests)


func _names() -> Array[String]:
	var names: Array[String] = []
	for request: FourXJoinRequest in alliance.requests():
		names.append(request.name)
	return names


func _asking() -> Array[String]:
	var ids: Array[String] = []
	for request: FourXJoinRequest in alliance.requests():
		ids.append(request.base_id)
	return ids


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
