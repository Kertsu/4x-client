extends "support/client_test.gd"
## The alliance: asking, founding, leaving, and what others do in the meantime.

const PackInMemory := preload("support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const WAIT_SECONDS := 20
const SECONDS_UNTIL_OLD := 30

var alliance: FourXAlliances
var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	alliance = client.alliance
	alliance.changed.connect(_note.bind("alliance"))
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_knows_nothing_until_the_server_has_answered() -> void:
	assert_false(alliance.is_known())
	assert_null(alliance.mine())
	assert_false(alliance.is_ally(_own_id()))
	assert_eq(_missing(), [])
	assert_eq([news, line.sent.size()], [[], 0])

	clock.advance(0)
	assert_true(alliance.is_known())
	assert_null(alliance.mine())
	assert_eq([news, line.sent.size()], [["alliance"], 1])


func test_shows_an_alliance_with_everybody_in_it() -> void:
	var ada := _found_with_ada()
	server.set_profile(ada, "second", "laurel", "Hello!")
	_look_later()

	var mine := alliance.mine()
	assert_eq([mine.name, mine.tag, mine.description], ["The Hall", "HALL", ""])
	assert_eq([mine.leader_id, mine.members.size()], [_own_id(), 2])
	assert_eq([mine.members[0].is_own, mine.members[1].is_own], [true, false])
	var member := mine.members[1]
	assert_eq([member.base_id, member.name, member.avatar], [ada, "Ada", "second"])
	assert_eq([member.frame, member.motto], ["laurel", "Hello!"])
	assert_eq(member.joined_ms, mine.members[0].joined_ms)


func test_an_ally_is_another_member() -> void:
	var ada := server.add_player("Ada")
	await alliance.found("The Hall", "HALL")
	assert_false(alliance.is_ally(ada))
	server.set_alliance(ada, alliance.mine().id)
	_look_later()

	assert_true(alliance.is_ally(ada))
	assert_false(alliance.is_ally(_own_id()), "that is the player")
	assert_false(alliance.is_ally("nobody"))
	assert_false(alliance.is_ally(""))


func test_two_players_without_an_alliance_are_no_allies() -> void:
	var ada := server.add_player("Ada")
	_look()

	assert_false(alliance.is_ally(ada))


## Others come and go without a word.
func test_reads_again_while_somebody_asks_but_not_often() -> void:
	_look()
	line.sent.clear()
	for step: int in SECONDS_UNTIL_OLD * 4 - 1:
		clock.advance(0.25)
		alliance.is_ally("nobody")
	assert_eq(line.sent.size(), 0)
	clock.advance(0.25)
	alliance.is_ally("nobody")
	clock.advance(0)
	assert_eq(line.sent.size(), 1)

	clock.advance(1000)
	assert_eq(line.sent_to("/alliance").size(), 1, "nobody asks")


func test_hears_at_once_of_what_the_fake_server_does() -> void:
	var ada := server.add_player("Ada")
	_look()
	line.has_doorbell = true
	var hall := server.add_alliance(_own_id(), "The Hall", "HALL")
	_look()
	assert_eq(alliance.mine().id, hall)
	server.set_alliance(ada, hall)
	_look()

	assert_true(alliance.is_ally(ada))


func test_a_request_that_waits_breaks_nothing() -> void:
	line.switch_to(WithRequest.new(server))
	_look()

	assert_true(alliance.is_known())
	assert_null(alliance.mine())


func test_the_result_comes_with_the_alliance() -> void:
	_look()
	line.sent.clear()
	line.seconds_back = 1
	_start(alliance.found.bind("The Hall", "HALL"))
	clock.advance(2.9)
	assert_eq(results, [])
	clock.advance(0.1)

	assert_true(results[0].ok)
	assert_eq(alliance.mine().name, "The Hall")
	assert_eq(line.sent.size(), 3)


func test_no_lost_answer_founds_twice() -> void:
	_look()
	line.lost_answers = 2
	_start(alliance.found.bind("The Hall", "HALL"))
	clock.advance(5)

	assert_true(results[0].ok)
	var sent := line.sent.filter(func(each: RequestScript) -> bool: return each.is_action())
	assert_eq(sent.size(), 3)
	assert_eq([sent[1].key, sent[2].key], [sent[0].key, sent[0].key])
	assert_eq(server._alliances._alliances.size(), 1)


func test_an_alliance_founded_without_an_answer_shows_up_later() -> void:
	_look()
	line.lost_answers = 1
	_start(alliance.found.bind("The Hall", "HALL"))
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_null(alliance.mine())

	line.is_cut = false
	clock.advance(16)
	assert_eq(alliance.mine().name, "The Hall")
	assert_eq(_missing(), ["ALREADY_IN_ALLIANCE"])


## The piece with the base would be good for 10 seconds.
func test_the_map_shows_the_tag_soon_after_founding_and_leaving() -> void:
	client.map.is_known()
	clock.advance(1)
	await alliance.found("The Hall", "HALL")
	client.map.is_known()
	clock.advance(0.5)
	assert_eq(client.map.bases_in(client.map.home())[0].alliance_tag, "HALL")

	await alliance.leave()
	client.map.is_known()
	clock.advance(0.5)
	assert_eq(client.map.bases_in(client.map.home())[0].alliance_tag, "")


func test_shows_a_new_picture_of_the_player_at_once() -> void:
	await alliance.found("The Hall", "HALL")
	await client.profile.set_avatar("second")
	_look()

	assert_eq(alliance.mine().members[0].avatar, "second")


func test_counts_down_to_the_next_alliance() -> void:
	await _found_and_leave()
	assert_eq(_missing(), ["ALLIANCE_COOLDOWN"])
	assert_eq(alliance.missing_for_founding("Other", "OTH")[0].needed, WAIT_SECONDS)
	clock.advance(WAIT_SECONDS - 0.5)
	assert_eq(alliance.missing_for_founding("Other", "OTH")[0].needed, 1)
	clock.advance(0.5)

	assert_eq(_missing(), [])
	assert_true((await alliance.found("Other", "OTH")).ok)


## So that the client never says that it is over before the server does.
func test_the_wait_starts_when_the_answer_is_in() -> void:
	await alliance.found("The Hall", "HALL")
	line.seconds_back = 2
	_start(alliance.leave)
	clock.advance(10)
	line.seconds_back = 0
	assert_true(results[0].ok)

	# The answer took 2 of the 10 seconds, and the reads after it don't count.
	assert_eq(alliance.missing_for_founding("Other", "OTH")[0].needed, WAIT_SECONDS - 8)


func test_tells_that_there_is_a_wait() -> void:
	await alliance.found("The Hall", "HALL")
	var told: Array[Array] = []
	alliance.changed.connect(func() -> void: told.append(_missing()))
	await alliance.leave()

	assert_eq(told[-1], ["ALLIANCE_COOLDOWN"])


func test_a_refused_leave_starts_no_wait() -> void:
	_look()

	assert_eq((await alliance.leave()).reason, "NOT_IN_ALLIANCE")
	assert_eq(_missing(), [])


func test_a_second_tap_on_leave_changes_no_wait() -> void:
	await alliance.found("The Hall", "HALL")
	_start(alliance.leave)
	_start(alliance.leave)
	clock.advance(5)

	assert_eq([results[0].ok, results[1].reason], [true, "NOT_IN_ALLIANCE"])
	assert_eq(alliance.missing_for_founding("Other", "OTH")[0].needed, WAIT_SECONDS - 5)


## The refusal names the end only in words for people.
func test_the_wait_is_not_known_when_somebody_else_ended_it() -> void:
	await alliance.found("The Hall", "HALL")
	server.set_alliance(_own_id(), "")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	assert_null(alliance.mine())
	assert_eq(_missing(), [])

	assert_eq((await alliance.found("Other", "OTH")).reason, "ALLIANCE_COOLDOWN")
	assert_eq(_missing(), [])


func test_the_wait_belongs_to_the_player_who_has_left() -> void:
	await _found_and_leave()
	client.sign_out()
	assert_false(alliance.is_known())
	await client.sign_in()

	assert_eq(_missing(), [])


func test_a_wait_is_not_left_to_the_next_player() -> void:
	await alliance.found("The Hall", "HALL")
	alliance.changed.connect(_change_player, CONNECT_ONE_SHOT)
	assert_true((await alliance.leave()).ok)

	assert_eq(_missing(), [])


func test_an_alliance_is_not_left_to_the_next_player() -> void:
	await alliance.found("The Hall", "HALL")
	client.sign_out()
	assert_null(alliance.mine())
	await client.sign_in()
	_look()

	assert_null(alliance.mine())


func test_passes_on_any_refusal() -> void:
	for order: Callable in [alliance.found.bind("The Hall", "HALL"), alliance.leave]:
		server.refuse_next_order("A_CODE_FROM_A_NEWER_ENGINE")
		var result: FourXResult = await order.call()
		assert_eq(result.reason, "A_CODE_FROM_A_NEWER_ENGINE")
		assert_eq(result.message, "refused on request")


func test_needs_a_player() -> void:
	client.sign_out()
	line.sent.clear()

	assert_eq(_missing(), [FourXResult.NOT_SIGNED_IN])
	assert_eq((await alliance.found("The Hall", "HALL")).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq((await alliance.leave()).reason, FourXResult.NOT_SIGNED_IN)
	assert_false(alliance.is_ally("nobody"))
	assert_eq(line.sent.size(), 0)


## The engine refuses even an empty tag there.
func test_a_game_without_tags_leaves_them_out() -> void:
	var pack := PackInMemory.new({"resources": [], "buildings": []})
	var plain_line := Line.new(FourXFakeServer.new(pack, clock), clock)
	var made := FourXClient.new(plain_line, pack, SessionMemory.new(), clock)
	add_child_autofree(made)
	await made.sign_in()
	assert_eq(reasons(made.alliance.missing_for_founding("The Hall")), [])
	assert_eq((await made.alliance.found("The Hall", "HALL")).reason, "INVALID_TAG")
	assert_true((await made.alliance.found("The Hall")).ok)

	assert_eq(made.alliance.mine().tag, "")
	var orders := plain_line.sent_to("/alliance").filter(
		func(each: RequestScript) -> bool: return each.is_action()
	)
	var body: Dictionary = orders[-1].body
	assert_eq(body, {"name": "The Hall"})
	await made.alliance.leave()
	assert_eq(reasons(made.alliance.missing_for_founding("The Hall")), [], "there is no wait")


## A server that says that the player has asked to join an alliance.
class WithRequest:
	extends FourXConnection
	var _server: FourXConnection

	func _init(server: FourXConnection) -> void:
		_server = server

	func address() -> String:
		return _server.address()

	func send(request: Request) -> Answer:
		var answer: Answer = await _server.send(request)
		if request.path.ends_with("/alliance"):
			var at := "2026-01-01T00:00:00.000Z"
			answer.body["request"] = {"baseId": "a", "allianceId": "b", "requestedAt": at}
		return answer


func _own_id() -> String:
	return sessions.find_session("line").base_id


## Gives the id of the other member.
func _found_with_ada() -> String:
	var ada := server.add_player("Ada")
	server.set_alliance(ada, server.add_alliance(_own_id(), "The Hall", "HALL"))
	return ada


func _found_and_leave() -> void:
	await alliance.found("The Hall", "HALL")
	assert_true((await alliance.leave()).ok)


func _change_player() -> void:
	client.sign_out()
	@warning_ignore("missing_await")
	client.sign_in()


func _look() -> void:
	alliance.is_known()
	clock.advance(0)


func _look_later() -> void:
	clock.advance(SECONDS_UNTIL_OLD)
	_look()


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _missing() -> Array[String]:
	return reasons(alliance.missing_for_founding("Other", "OTH"))
