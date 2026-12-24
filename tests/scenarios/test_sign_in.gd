extends "scenario_test.gd"
## Who the player is, and how they come back to their base: after a restart, after months or on
## another phone.

const Session := preload("res://addons/4x_client/session/session.gd")
const Uuid := preload("res://addons/4x_client/shared/uuid.gd")


func test_founds_a_base_and_continues_after_a_restart() -> void:
	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.amount_of("food"), 100)
	assert_eq(client.amount_of("gems"), 5)
	assert_eq(client.storage_of("gems"), INF)
	assert_eq(client.level_of("hall"), 1)
	assert_eq(client.level_of("barracks"), 0)

	await client.upgrade("barracks")
	await pass_time(7)
	restart()
	assert_eq(client.level_of("hall"), 0)

	result = await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.level_of("hall"), 1)
	assert_eq(client.amount_of("food"), 107)
	assert_eq(client.builds()[0].building_id, "barracks")
	assert_eq(client.time_left(client.builds()[0]), 8.0)


## Such as on a title screen. Nothing is produced for a base that isn't there yet.
func test_founds_a_base_after_a_while() -> void:
	await pass_time(60)
	await client.sign_in()
	assert_eq(client.amount_of("food"), 100)

	await pass_time(7)
	assert_eq(client.amount_of("food"), 107)


func test_starts_over_after_signing_out() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	client.sign_out()
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_eq(client.builds(), [])
	assert_eq(client.amount_of("wood"), 300)


func test_refuses_a_player_it_does_not_know() -> void:
	var session := Session.new()
	session.refresh_token = "a token of another server"
	session.base_id = Uuid.random()
	sessions.save_session("line", session)

	var result := await client.sign_in()
	assert_eq(result.reason, "NOT_FOUND")


func test_refuses_a_base_it_does_not_know() -> void:
	await client.sign_in()
	await until_answered()
	var session := sessions.find_session("line")
	session.base_id = Uuid.random()
	sessions.save_session("line", session)
	restart()

	var result := await client.sign_in()
	assert_eq(result.reason, "NOT_FOUND")


## The answer to the founding never arrived, and since then the engine has forgotten its key.
func test_finds_a_base_that_was_founded_long_ago() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	var session := sessions.find_session("line")
	session.base_id = ""
	session.founding_key = Uuid.random()
	sessions.save_session("line", session)
	restart()

	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.builds()[0].building_id, "barracks")
	assert_ne(sessions.find_session("line").base_id, "")


func test_an_order_whose_token_has_run_out() -> void:
	await client.sign_in()
	await pass_time(1000)
	assert_eq(line.sent_to("/auth/refresh").size(), 1)
	await pass_time(890)
	var result := await client.upgrade("barracks")

	assert_true(result.ok)
	assert_eq(line.sent_to("/auth/refresh").size(), 2)
	assert_eq(line.sent_to("/builds").size(), 2)
	assert_eq(client.amount_of("wood"), 240)


func test_a_new_token_that_got_lost() -> void:
	await client.sign_in()
	await until_answered()
	restart()
	line.lost_answers = 1
	start(client.sign_in)
	await pass_time(1)
	assert_true(results[0].ok)
	assert_eq(line.sent_to("/auth/refresh").size(), 2)

	await pass_time(1000)
	assert_true((await client.upgrade("barracks")).ok)
	assert_eq(line.sent_to("/auth/sign-in").size(), 1)


## By then the server takes the token for a stolen one and ends the session.
func test_a_new_token_that_was_lost_for_too_long() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	restart()
	line.lost_answers = 1
	start(client.sign_in)
	await until_answered()
	line.is_cut = true
	await pass_time(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)

	line.is_cut = false
	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.level_of("barracks"), 1)
	assert_eq(ended, [])


func test_comes_back_after_months() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	restart()
	skip(61 * SECONDS_PER_DAY)

	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.level_of("barracks"), 1)


func test_stops_when_the_player_continues_on_another_phone() -> void:
	await client.sign_in()
	await until_answered()
	var other := make_other_phone()
	await other.sign_in()
	await other.upgrade("barracks")

	var result := await client.upgrade("farm")
	assert_eq(result.reason, "SESSION_REVOKED")
	await until_answered()
	assert_eq(ended, ["signed-in-elsewhere"])
	assert_false(client.is_signed_in())
	await pass_time(60)
	assert_true(other.is_signed_in())

	result = await client.sign_in()
	await until_answered()
	assert_true(result.ok)
	assert_eq(client.level_of("barracks"), 1)
	result = await other.upgrade("farm")
	assert_eq(result.reason, "SESSION_REVOKED")


## Opening the game is the player's choice to play here.
func test_opens_on_this_phone_after_playing_on_another() -> void:
	await client.sign_in()
	await until_answered()
	var other := make_other_phone()
	await other.sign_in()
	await other.upgrade("barracks")
	restart()

	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.builds()[0].building_id, "barracks")
	assert_eq(ended, [])
