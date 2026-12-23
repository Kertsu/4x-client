extends "support/client_test.gd"
## Leading an alliance, and what a player sees who was sent away.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const WAIT_SECONDS := 20
const SECONDS_UNTIL_OLD := 30

var alliance: FourXAlliances
var results: Array[FourXResult]


## With room for many players, and for three in an alliance.
func pack_folder() -> String:
	return "res://tests/content_for_three"


func before_each() -> void:
	super()
	results = []
	alliance = client.alliance
	await client.sign_in()
	line.sent.clear()


func test_describing_puts_a_text_in_the_place_of_the_other() -> void:
	await _found_with([])
	line.sent.clear()
	assert_true((await alliance.set_description("We meet at eight\n")).ok)

	var sent := line.sent_to("/alliance/description")[0]
	assert_eq([sent.method, sent.body], [RequestScript.PUT, {"description": "We meet at eight\n"}])
	assert_ne(sent.key, "")
	assert_eq(alliance.mine().description, "We meet at eight\n")


func test_says_what_is_missing_for_a_description() -> void:
	assert_eq(_missing("a"), ["NOT_IN_ALLIANCE"])
	var ids := await _found_with(["Ada"])
	assert_eq(_missing("a".repeat(500)), [])
	assert_eq(_missing("a".repeat(501)), ["DESCRIPTION_TOO_LONG"])
	assert_true((await alliance.hand_over_to(ids[0])).ok)
	assert_eq(_missing("a".repeat(501)), ["NOT_PERMITTED", "DESCRIPTION_TOO_LONG"])


func test_a_member_who_was_sent_away_is_gone_with_the_result() -> void:
	var ids := await _found_with(["Ada", "Bob"])
	var everywhere := Rect2i(Vector2i.ZERO, client.map.size())
	client.map.is_known(everywhere)
	clock.advance(1)
	assert_eq(_tags_in(everywhere), ["HALL", "HALL", "HALL"])
	assert_true((await alliance.kick(ids[0])).ok)

	assert_eq([alliance.is_ally(ids[0]), alliance.is_ally(ids[1])], [false, true])
	assert_eq(alliance.mine().members.size(), 2)
	client.map.is_known(everywhere)
	clock.advance(1)
	assert_eq(_tags_in(everywhere), ["", "HALL", "HALL"])


func test_a_lead_that_was_handed_over_shows_with_the_result() -> void:
	var ids := await _found_with(["Ada", "Bob"])
	assert_true((await alliance.hand_over_to(ids[1])).ok)

	assert_eq(alliance.mine().leader_id, ids[1])
	assert_eq(_members(), [_own_id()] + ids)


## In a game with ranks the server can say yes, and only it knows.
func test_the_client_holds_no_order_back() -> void:
	var ids := await _found_with(["Ada", "Bob"])
	await alliance.hand_over_to(ids[0])
	line.sent.clear()
	for order: Callable in _orders(ids[1]):
		var result: FourXResult = await order.call()
		assert_eq(result.reason, "NOT_PERMITTED")

	assert_eq(_sent_orders().size(), 4)


func test_ending_it_starts_the_wait_like_leaving() -> void:
	await _found_with(["Ada"])
	line.seconds_back = 2
	_start(alliance.disband)
	clock.advance(10)
	line.seconds_back = 0
	assert_true(results[0].ok)
	assert_null(alliance.mine())

	# The answer took 2 of the 10 seconds.
	var missing := alliance.missing_for_asking()[0]
	assert_eq([missing.reason, missing.needed], ["ALLIANCE_COOLDOWN", WAIT_SECONDS - 8])
	clock.advance(WAIT_SECONDS - 8)
	assert_eq(alliance.missing_for_asking(), [])


func test_a_refused_end_starts_no_wait() -> void:
	assert_eq((await alliance.disband()).reason, "NOT_IN_ALLIANCE")
	assert_eq(alliance.missing_for_asking(), [])


func test_the_requests_end_with_the_alliance() -> void:
	await _found_with([])
	server.add_join_request(server.add_player("Ada"), alliance.mine().id)
	_play(1, alliance.requests)
	assert_eq(alliance.requests().size(), 1)
	await alliance.disband()
	line.sent.clear()
	_play(60, func() -> void: assert_eq(alliance.requests(), []))

	assert_eq(line.sent_to("/alliance/requests"), [])
	assert_eq(alliance._keeper._answers.size(), 1, "only the membership is left")


## The key sees to that. Without it, whoever has handed the lead over may not do it again.
func test_a_lost_answer_runs_nothing_twice() -> void:
	var ids := await _found_with(["Ada", "Bob"])
	for order: Callable in [
		alliance.set_description.bind("Come in"),
		alliance.kick.bind(ids[0]),
		alliance.hand_over_to.bind(ids[1]),
	]:
		_lose_two_answers_to(order)
		assert_eq(alliance.mine().description, "Come in")
	assert_eq([alliance.mine().leader_id, _members()], [ids[1], [_own_id(), ids[1]]])


func test_a_lost_answer_ends_the_alliance_only_once() -> void:
	await _found_with(["Ada"])
	_lose_two_answers_to(alliance.disband)

	assert_null(alliance.mine())
	assert_eq(reasons(alliance.missing_for_asking()), ["ALLIANCE_COOLDOWN"])


## Nobody knows then whether it has run, and the client doesn't guess.
func test_an_order_without_an_answer_shows_up_later() -> void:
	var ids := await _found_with(["Ada"])
	line.lost_answers = 1
	_start(alliance.hand_over_to.bind(ids[0]))
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)

	line.is_cut = false
	clock.advance(16)
	assert_eq(alliance.mine().leader_id, ids[0])


func test_who_was_sent_away_sees_it_within_half_a_minute() -> void:
	var ids := await _let_in_by_ada()
	_play(1, alliance.mine)
	_send_the_player_away()
	var told: Array[Array] = []
	alliance.changed.connect(
		func() -> void: told.append([alliance.mine(), alliance.is_ally(ids[0]), alliance.asked()])
	)
	_play(SECONDS_UNTIL_OLD, alliance.mine)

	assert_eq(told, [[null, false, ""]], "it is told once, with everything gone")


func test_the_map_and_the_requests_go_with_the_old_alliance() -> void:
	await _let_in_by_ada()
	server.add_join_request(server.add_player("Cleo"), alliance.mine().id)
	_play(1, alliance.requests)
	assert_eq(alliance.requests()[0].name, "Cleo")
	client.map.is_known()
	clock.advance(1)
	assert_eq(client.map.bases_in(client.map.home())[0].alliance_tag, "HALL")
	_send_the_player_away()
	# The map was read just before, and would be good for longer.
	clock.advance(SECONDS_UNTIL_OLD - 5)
	client.map.is_known()
	clock.advance(5)
	alliance.mine()
	clock.advance(0.1)

	assert_eq([alliance.mine(), alliance.requests()], [null, []])
	assert_eq(alliance._keeper._answers.size(), 1, "only the membership is left")
	client.map.is_known()
	clock.advance(0.5)
	assert_eq(client.map.bases_in(client.map.home())[0].alliance_tag, "")


## Their next order finds it out before that.
func test_who_was_sent_away_learns_it_from_a_refusal() -> void:
	await _let_in_by_ada()
	_send_the_player_away()
	assert_eq((await alliance.set_description("Mine")).reason, "NOT_IN_ALLIANCE")

	assert_null(alliance.mine())


func test_passes_on_any_refusal() -> void:
	for order: Callable in _orders("a"):
		server.refuse_next_order("A_CODE_FROM_A_NEWER_ENGINE")
		var result: FourXResult = await order.call()
		assert_eq(
			[result.reason, result.message], ["A_CODE_FROM_A_NEWER_ENGINE", "refused on request"]
		)


func test_needs_a_player() -> void:
	client.sign_out()
	line.sent.clear()
	for order: Callable in _orders("a"):
		var result: FourXResult = await order.call()
		assert_eq(result.reason, FourXResult.NOT_SIGNED_IN)

	assert_eq(_missing("a"), [FourXResult.NOT_SIGNED_IN])
	assert_eq(line.sent, [])


func _orders(base_id: String) -> Array[Callable]:
	return [
		alliance.set_description.bind("Come in"),
		alliance.kick.bind(base_id),
		alliance.hand_over_to.bind(base_id),
		alliance.disband,
	]


## The player leads an alliance with these in it. Gives their ids.
func _found_with(names: Array[String]) -> Array[String]:
	assert_true((await alliance.found("The Hall", "HALL")).ok)
	return _add_members(names)


## The player is a member of Ada's alliance, with Bob. Gives the ids of the two.
func _let_in_by_ada() -> Array[String]:
	var ada := server.add_player("Ada")
	server.set_alliance(_own_id(), server.add_alliance(ada, "The Hall", "HALL"))
	alliance.is_known()
	clock.advance(0)
	var ids: Array[String] = [ada]
	ids.append_array(_add_members(["Bob"]))
	return ids


func _add_members(names: Array[String]) -> Array[String]:
	var ids: Array[String] = []
	for each: String in names:
		ids.append(server.add_player(each))
		clock.advance(1)
		server.set_alliance(ids[-1], alliance.mine().id)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	alliance.is_known()
	clock.advance(0)
	return ids


## Ada does it, who has no client here.
func _send_the_player_away() -> void:
	server.set_alliance(_own_id(), "")


func _lose_two_answers_to(order: Callable) -> void:
	line.sent.clear()
	results.clear()
	line.lost_answers = 2
	_start(order)
	clock.advance(5)

	assert_true(results[0].ok, results[0].reason)
	var sent := _sent_orders()
	assert_eq([sent.size(), sent[1].key, sent[2].key], [3, sent[0].key, sent[0].key])


func _sent_orders() -> Array[RequestScript]:
	return line.sent.filter(func(each: RequestScript) -> bool: return each.is_action())


## Asks four times a second, like a screen.
func _play(seconds: float, question: Callable) -> void:
	for step: int in int(seconds * 4):
		question.call()
		clock.advance(0.25)


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _missing(description: String) -> Array[String]:
	return reasons(alliance.missing_for_describing(description))


func _members() -> Array[String]:
	var ids: Array[String] = []
	for member: FourXAllianceMember in alliance.mine().members:
		ids.append(member.base_id)
	return ids


func _tags_in(area: Rect2i) -> Array[String]:
	var tags: Array[String] = []
	for base: FourXMapBase in client.map.bases_in(area):
		tags.append(base.alliance_tag)
	tags.sort()
	return tags


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
