extends "scenario_test.gd"
## Deleting the account: asking for it, taking it back, and what is left after the day has come.

const SECONDS_TO_WAIT := 14 * SECONDS_PER_DAY


func test_an_account_that_stays() -> void:
	await client.sign_in()
	await _look()
	assert_ne(client.account.id(), "")
	assert_false(client.account.is_to_be_deleted())

	assert_true((await client.account.keep()).ok)
	assert_false(client.account.is_to_be_deleted())


func test_a_player_who_changes_their_mind() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	assert_true((await client.account.delete()).ok)
	assert_false(client.is_signed_in())
	await sleep_days(3)

	assert_true((await client.sign_in()).ok)
	assert_eq(client.level_of("barracks"), 1)
	await _look()
	assert_true(client.account.is_to_be_deleted())
	assert_almost_eq(client.account.time_until_deletion(), 11.0 * SECONDS_PER_DAY, 1.0)

	assert_true((await client.account.keep()).ok)
	assert_false(client.account.is_to_be_deleted())
	await sleep_days(20)
	await run_maintenance()
	assert_true((await client.upgrade("farm")).ok)
	assert_eq(ended, [])


func test_asking_again_keeps_the_first_date() -> void:
	await client.sign_in()
	await client.account.delete()
	await sleep_days(5)
	await client.sign_in()
	assert_true((await client.account.delete()).ok)

	await client.sign_in()
	await _look()
	assert_almost_eq(client.account.time_until_deletion(), 9.0 * SECONDS_PER_DAY, 1.0)


func test_asking_whose_answer_got_lost() -> void:
	await client.sign_in()
	await until_answered()
	line.lost_answers = 1
	start(client.account.delete)
	await pass_time(1)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/deletion").size(), 2)
	assert_eq(ended, [])
	await client.sign_in()
	await _look()
	assert_true(client.account.is_to_be_deleted())


func test_every_token_of_the_account_ends_with_it() -> void:
	await client.sign_in()
	var access_token := line.sent[-1].token
	await client.account.delete()

	var refresh_token := sessions.find_session("line").refresh_token
	var reading := RequestScript.read("/accounts/me")
	reading.token = access_token
	var refreshing := RequestScript.action("/auth/refresh", {"refreshToken": refresh_token}, "")
	for request: FourXConnection.Request in [reading, refreshing]:
		var answer := await transcripts[0].send(request)
		assert_eq(answer.code(), "SESSION_REVOKED")
		assert_eq(str(answer.body["reason"]), "deletion")


## It waits some seconds longer than the date says, in case clocks differ.
func test_keeps_it_at_the_last_moment() -> void:
	await client.sign_in()
	await client.account.delete()
	await client.sign_in()
	await until_answered()
	skip(SECONDS_TO_WAIT + 4)
	await run_maintenance()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	await _look()
	assert_eq(client.account.time_until_deletion(), 0.0)
	assert_true((await client.account.keep()).ok)

	skip(60)
	await run_maintenance()
	assert_true((await client.upgrade("barracks")).ok)


func test_says_that_the_account_is_gone_until_the_player_starts_over() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	var old_base := sessions.find_session("line").base_id
	await client.account.delete()
	skip(SECONDS_TO_WAIT + 5)
	await run_maintenance()

	assert_eq((await client.sign_in()).reason, FourXResult.ACCOUNT_DELETED)
	assert_eq((await client.sign_in()).reason, FourXResult.ACCOUNT_DELETED)
	assert_eq(line.sent_to("/bases").size(), 1, "it founds no other base")

	# What the server says about the old base to the new account that the secret has now.
	var secret := sessions.find_session("line").guest_secret
	var signing_in := RequestScript.action(
		"/auth/sign-in", {"provider": "guest", "credential": secret}, ""
	)
	var reading := RequestScript.read("/bases/%s" % old_base)
	reading.token = (await transcripts[0].send(signing_in)).body["accessToken"]
	assert_eq((await transcripts[0].send(reading)).code(), "NOT_FOUND")

	client.sign_out()
	assert_true((await client.sign_in()).ok)
	assert_eq(client.level_of("barracks"), 0)
	assert_eq(client.amount_of("wood"), 300)


func test_the_day_comes_while_somebody_plays() -> void:
	await client.sign_in()
	await client.account.delete()
	await client.sign_in()
	await _look()
	skip(SECONDS_TO_WAIT + 5)
	await run_maintenance()

	assert_eq((await client.account.keep()).reason, FourXResult.ACCOUNT_DELETED)
	await until_answered()
	assert_eq(ended, [FourXResult.ACCOUNT_DELETED])
	assert_false(client.is_signed_in())


## The token still works by its time, but its session is gone.
func test_the_day_comes_between_two_orders() -> void:
	await client.sign_in()
	await client.account.delete()
	skip(SECONDS_TO_WAIT - 60)
	await client.sign_in()
	assert_true((await client.upgrade("barracks")).ok)
	skip(65)
	await run_maintenance()

	assert_eq((await client.upgrade("farm")).reason, FourXResult.ACCOUNT_DELETED)
	await until_answered()
	assert_eq(ended, [FourXResult.ACCOUNT_DELETED])


func test_what_others_see_of_a_player_who_is_gone() -> void:
	await client.sign_in()
	await client.profile.set_motto("For the hall")
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	var other := join()
	await other.client.sign_in()
	# Two who came in at the same moment are in any order on the engine.
	await pass_time(1)
	await let_into_alliance(other, client)
	await client.account.delete()
	skip(SECONDS_TO_WAIT + 5)
	await run_maintenance()

	# The other one has just read the alliance, so only a new look shows what happened since.
	other.client.notification(NOTIFICATION_APPLICATION_RESUMED)
	other.client.alliance.is_known()
	await pass_time(1)
	var mine := other.client.alliance.mine()
	assert_eq(mine.members.size(), 1)
	assert_true(mine.members[0].is_own)
	assert_eq(mine.leader_id, mine.members[0].base_id)
	# One piece of the map that both bases reach into. With several, the mirror would show in the order
	# in which they are read.
	var corner := Rect2i(0, 0, 3, 3)
	other.client.map.is_known(corner)
	await pass_time(1)
	assert_eq(other.client.map.bases_in(corner).size(), 2, "the base stays")


func _look() -> void:
	client.account.is_known()
	await pass_time(0.5)
