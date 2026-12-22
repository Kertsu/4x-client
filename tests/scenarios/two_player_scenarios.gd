@abstract
extends "scenarios.gd"
## What two players do on one server, for the fake server and the real engine like all scenarios.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")


func test_two_players_play_side_by_side() -> void:
	await client.sign_in()
	var other := join()
	await other.client.sign_in()
	await client.upgrade("barracks")
	await other.client.upgrade("farm")
	await pass_time(7)
	await other.client.upgrade("storehouse")
	assert_eq(client.amount_of("wood"), 240)
	assert_eq(client.builds().size(), 1)
	assert_eq(other.client.amount_of("wood"), 250)
	assert_eq(other.client.builds().size(), 2)

	await pass_time(30)
	assert_eq(finished(), ["barracks 1"])
	assert_eq(finished(other.news), ["storehouse 1", "farm 2"])
	assert_eq(client.rate_of("food"), 3600.0)
	assert_eq(other.client.rate_of("food"), 7200.0)


func test_two_players_find_their_own_bases_after_a_restart() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	var other := join()
	await other.client.sign_in()
	await other.client.upgrade("farm")
	restart()
	await other.client.upgrade("storehouse")
	await pass_time(20)

	assert_true((await client.sign_in()).ok)
	assert_eq(client.level_of("barracks"), 1)
	assert_eq(client.amount_of("wood"), 240)
	await client.train("guard", 2)
	restart_other(other)
	assert_true((await other.client.sign_in()).ok)
	assert_eq(other.client.level_of("barracks"), 0)
	assert_eq(other.client.builds()[0].building_id, "farm")
	assert_eq(other.client.trainings(), [])


## As in `test_finds_a_base_that_was_founded_long_ago`, and here another player came after that.
func test_finds_the_right_one_of_two_bases_founded_long_ago() -> void:
	await client.sign_in()
	var session := sessions.find_session("line")
	var base_id := session.base_id
	session.base_id = ""
	session.founding_key = Uuid.random()
	sessions.save_session("line", session)
	restart()
	var other := join()
	await other.client.sign_in()

	assert_true((await client.sign_in()).ok)
	assert_eq(sessions.find_session("line").base_id, base_id)


## Which of the two the server answers first is up to the server.
func test_two_players_do_everything_at_the_same_moment() -> void:
	var other := join()
	start(client.sign_in)
	start(other.client.sign_in)
	await until_answered()
	start(client.upgrade.bind("barracks"))
	start(other.client.upgrade.bind("barracks"))
	await pass_time(15)
	start(client.train.bind("guard", 4))
	start(other.client.train.bind("guard", 3))
	await pass_time(20)

	assert_eq(results.size(), 6)
	assert_true(results.all(func(result: FourXResult) -> bool: return result.ok))
	assert_eq(finished(), ["barracks 1", "4 guard"])
	assert_eq(finished(other.news), ["barracks 1", "3 guard"])
	assert_eq(client.units_of("guard"), 4)
	assert_eq(other.client.units_of("guard"), 3)


func test_refuses_the_base_of_another_player() -> void:
	await client.sign_in()
	var other := join()
	await other.client.sign_in()
	var base_id := sessions.find_session("line").base_id
	var path := "/bases/%s/builds" % base_id
	var order := RequestScript.action(path, {"buildingId": "farm", "slot": 0})
	assert_eq((await send_as(other, order)).code(), "NOT_FOUND")

	var session := other.sessions.find_session("line")
	session.base_id = base_id
	other.sessions.save_session("line", session)
	restart_other(other)
	assert_eq((await other.client.sign_in()).reason, "NOT_FOUND")

	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	assert_eq(client.builds(), [])
	assert_true((await client.upgrade("farm")).ok)


func test_an_order_sent_twice_runs_once_for_each_player() -> void:
	await client.sign_in()
	var other := join()
	await other.client.sign_in()
	line.lost_answers = 1
	other.line.lost_answers = 1
	start(client.upgrade.bind("barracks"))
	await until_answered()
	start(other.client.upgrade.bind("farm"))
	await pass_time(1)

	assert_true(results[0].ok and results[1].ok)
	assert_eq(line.sent_to("/builds").size(), 2)
	assert_eq(other.line.sent_to("/builds").size(), 2)
	assert_eq(client.builds().size(), 1)
	assert_eq(client.amount_of("wood"), 240)
	assert_eq(other.client.builds().size(), 1)
	assert_eq(other.client.amount_of("wood"), 280)


## A key belongs to the player who sends it. Two phones never make the same one, so this does.
func test_the_same_key_from_two_players_is_two_orders() -> void:
	await client.sign_in()
	var other := join()
	var session := Session.new()
	session.founding_key = sessions.find_session("line").founding_key
	other.sessions.save_session("line", session)
	assert_true((await other.client.sign_in()).ok)
	assert_ne(other.sessions.find_session("line").base_id, sessions.find_session("line").base_id)

	await client.upgrade("farm")
	var key := line.sent[-1].key
	var path := "/bases/%s/builds" % other.sessions.find_session("line").base_id
	var order := RequestScript.action(path, {"buildingId": "farm", "slot": 0}, key)
	assert_true((await send_as(other, order)).is_ok())
	assert_true((await send_as(other, order)).is_ok())

	other.client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	assert_eq(other.client.builds().size(), 1)
	assert_eq(other.client.amount_of("wood"), 280)


## The answer to a claim is kept by its key, so nobody must get the one of the other player.
func test_the_same_key_from_two_players_is_two_claims() -> void:
	await client.sign_in()
	await pass_time(890)
	var other := join()
	await other.client.sign_in()
	assert_true((await client.daily_reward.claim()).ok)
	assert_eq(client.amount_of("food"), 1000)

	var claim := line.sent_to("/%s/sign-in" % sessions.find_session("line").base_id)[0]
	var path := "/bases/%s/sign-in" % other.sessions.find_session("line").base_id
	for time: int in 2:
		var answer := await send_as(other, RequestScript.action(path, null, claim.key))
		var given: Dictionary = answer.body.get("resources", {})
		assert_eq(given, {"food": 50.0})
	var given_again: Dictionary = (await line.send(claim)).body.get("resources", {})
	assert_eq(given_again, {"food": 10.0})

	other.client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	assert_eq(other.client.amount_of("food"), 150)


func test_one_player_continuing_elsewhere_does_not_stop_another() -> void:
	await client.sign_in()
	var other := join()
	await other.client.sign_in()
	var other_phone := make_other_phone()
	await other_phone.sign_in()
	assert_true((await other.client.upgrade("farm")).ok)
	assert_eq((await client.upgrade("farm")).reason, "SESSION_REVOKED")

	await pass_time(1000)
	assert_eq(ended, ["signed-in-elsewhere"])
	assert_eq(other.ended, [])
	assert_eq(other.client.level_of("farm"), 2)
	assert_true((await other_phone.upgrade("barracks")).ok)


## Another player on the same server. Every player has a transcript of their own.
func join() -> OtherPlayer:
	var transcript := Transcript.new(server)
	transcripts.append(transcript)
	var other := add_player(transcript)
	lines.append(other.line)
	return other


## Sends something that the client of `other` wouldn't.
func send_as(other: OtherPlayer, request: RequestScript) -> FourXConnection.Answer:
	request.token = other.line.sent[-1].token
	return await other.line.send(request)
