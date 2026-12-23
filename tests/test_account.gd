extends "support/client_test.gd"
## The account: its id, deleting it, taking that back, and what is left once it is gone.

const BaseViews := preload("support/base_views.gd")
const ScriptedConnection := preload("support/scripted_connection.gd")

## The first thing that is read of a player who has come in.
const NO_VIP := {"level": 0, "points": 0, "bonuses": {}, "dailyClaimed": false}

const SECONDS_PER_DAY := 24 * 3600
const SECONDS_TO_WAIT := 14 * SECONDS_PER_DAY

var account: FourXAccount
var results: Array[FourXResult]
var changes: int


func before_each() -> void:
	super()
	account = client.account
	account.changed.connect(func() -> void: changes += 1)
	results = []
	changes = 0
	await client.sign_in()
	line.sent.clear()


func test_a_game_that_never_asks_sends_nothing() -> void:
	clock.advance(60)
	assert_eq(line.sent_to("/accounts/me").size(), 0)


func test_knows_the_id_once_somebody_has_asked() -> void:
	assert_false(account.is_known())
	assert_eq(account.id(), "")
	clock.advance(0)

	assert_true(account.is_known())
	assert_eq(account.id(), sessions.find_session("line").account_id)
	assert_false(account.is_to_be_deleted())
	assert_eq(account.time_until_deletion(), 0.0)
	assert_eq(changes, 1)
	assert_eq(line.sent_to("/accounts/me").size(), 1)


func test_deleting_signs_the_player_out() -> void:
	_look()
	news.clear()
	var result := await account.delete()

	assert_true(result.ok)
	assert_false(client.is_signed_in())
	assert_false(account.is_known())
	assert_false(account.is_to_be_deleted())
	assert_eq(account.time_until_deletion(), 0.0)
	assert_eq(ended, [], "the result says it")
	var sent := line.sent_to("/deletion")[0]
	assert_eq([sent.method, sent.path, sent.key], ["POST", "/accounts/me/deletion", ""])

	line.sent.clear()
	clock.advance(3600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(3600)
	assert_eq(line.sent.size(), 0, "nobody comes back by themselves")
	assert_eq(ended, [])


func test_signing_in_again_leads_to_the_base_and_shows_how_long_it_is() -> void:
	await client.upgrade("barracks")
	await account.delete()
	let_phone_sleep(SECONDS_PER_DAY)
	assert_true((await client.sign_in()).ok)
	assert_eq(client.level_of("barracks"), 1)
	_look()

	assert_true(account.is_to_be_deleted())
	assert_almost_eq(account.time_until_deletion(), float(SECONDS_TO_WAIT - SECONDS_PER_DAY), 1.0)
	clock.advance(60)
	assert_almost_eq(
		account.time_until_deletion(), float(SECONDS_TO_WAIT - SECONDS_PER_DAY - 60), 1.0
	)


## The phone's clock has no part in it.
func test_counts_by_the_clock_of_the_server() -> void:
	await account.delete()
	clock.change_wall_clock(-900 * SECONDS_PER_DAY)
	await client.sign_in()
	_look()

	assert_almost_eq(account.time_until_deletion(), float(SECONDS_TO_WAIT), 1.0)


func test_the_date_shows_after_a_restart_too() -> void:
	await account.delete()
	await client.sign_in()
	restart()
	account = client.account
	await client.sign_in()
	assert_eq(line.sent_to("/auth/refresh").size(), 2)
	_look()

	assert_true(account.is_to_be_deleted())


func test_keeping_the_account_takes_it_back() -> void:
	await account.delete()
	await client.sign_in()
	_look()
	line.sent.clear()
	var result := await account.keep()

	assert_true(result.ok)
	assert_false(account.is_to_be_deleted())
	assert_true(account.is_known())
	assert_true(client.is_signed_in())
	var sent := line.sent[0]
	assert_eq([sent.method, sent.path, sent.key], ["DELETE", "/accounts/me/deletion", ""])

	let_phone_sleep(20 * SECONDS_PER_DAY)
	clock.advance(5)
	assert_true((await client.upgrade("barracks")).ok)
	assert_eq(ended, [])


func test_keeping_an_account_that_stays_changes_nothing() -> void:
	assert_true((await account.keep()).ok)
	assert_false(account.is_to_be_deleted())
	assert_true(client.is_signed_in())


func test_a_lost_answer_still_tells_that_it_worked() -> void:
	line.lost_answers = 1
	_start(account.delete)
	assert_eq(results.size(), 0)
	clock.advance(5)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/deletion").size(), 2)
	assert_false(client.is_signed_in())
	assert_eq(ended, [])

	await client.sign_in()
	_look()
	assert_true(account.is_to_be_deleted())


## Between the two, the token has run out, so it is the refresh that is refused.
func test_a_lost_answer_and_a_token_that_ran_out() -> void:
	clock.advance(895)
	line.lost_answers = 1
	_start(account.delete)
	line.is_cut = true
	clock.advance(10)
	line.is_cut = false
	clock.advance(15)

	assert_true(results[0].ok)
	assert_eq(line.sent[-1].path, "/auth/refresh")
	assert_eq(ended, [])


func test_a_lost_answer_after_which_the_account_is_gone() -> void:
	line.lost_answers = 1
	_start(account.delete)
	server.skip(15 * SECONDS_PER_DAY)
	clock.advance(5)

	assert_true(results[0].ok)
	assert_eq(ended, [])
	assert_false(client.is_signed_in())
	assert_eq((await client.sign_in()).reason, FourXResult.ACCOUNT_DELETED)


## Nobody got the result, so the end of the session is news.
func test_tells_the_end_when_the_result_never_came() -> void:
	line.lost_answers = 1
	_start(account.delete)
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_true(client.is_signed_in())
	assert_eq(ended, [])

	line.is_cut = false
	clock.advance(20)
	assert_eq(ended, ["deletion"])
	assert_false(client.is_signed_in())
	assert_true(client.is_online())


func test_never_ran_without_a_connection() -> void:
	line.is_cut = true
	_start(account.delete)
	clock.advance(31)
	line.is_cut = false
	news.clear()
	clock.advance(20)

	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_true(client.is_signed_in())
	assert_has(news, "restored")
	_look()
	assert_false(account.is_to_be_deleted())


func test_two_taps_ask_for_the_same_thing() -> void:
	line.seconds_back = 1
	_start(account.delete)
	_start(account.delete)
	clock.advance(5)

	assert_eq(results.map(func(result: FourXResult) -> bool: return result.ok), [true, true])
	assert_eq(ended, [])


func test_asking_again_keeps_the_first_date_and_signs_out_too() -> void:
	await account.delete()
	let_phone_sleep(SECONDS_PER_DAY)
	await client.sign_in()
	assert_true((await account.delete()).ok)
	assert_false(client.is_signed_in())
	assert_eq(ended, [])

	await client.sign_in()
	_look()
	assert_almost_eq(account.time_until_deletion(), float(SECONDS_TO_WAIT - SECONDS_PER_DAY), 1.0)


## The answer to the deletion is no answer to them.
func test_orders_that_wait_end_with_a_reason_of_their_own() -> void:
	line.seconds_back = 1
	_start(account.delete)
	_start(client.upgrade.bind("barracks"))
	_start(client.train.bind("guard", 1))
	_start(account.keep)
	clock.advance(5)

	assert_eq(results.size(), 4)
	var given := results.map(func(result: FourXResult) -> String: return result.reason)
	given.sort()
	assert_eq(given, ["", "SESSION_REVOKED", "SESSION_REVOKED", "SESSION_REVOKED"])


func test_the_result_comes_before_the_end_of_another_reason() -> void:
	var told: Array[String] = []
	client.session_ended.connect(
		func(reason: String) -> void: told.append("%s after %d" % [reason, results.size()])
	)
	server.end_session()
	line.seconds_back = 1
	_start(account.delete)
	clock.advance(1)

	assert_eq(results[0].reason, "SESSION_REVOKED")
	assert_eq(told, ["signed-in-elsewhere after 1"])


func test_can_sign_in_again_with_the_result_in_hand() -> void:
	_start(_delete_and_come_back)
	clock.advance(1)

	assert_true(results[0].ok)
	assert_true(client.is_signed_in())


func test_needs_a_player() -> void:
	client.sign_out()
	line.sent.clear()

	assert_eq((await account.delete()).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq((await account.keep()).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(line.sent.size(), 0)


func test_another_phone_hears_why_and_stays_out() -> void:
	server.end_session("deletion")
	var result := await client.upgrade("barracks")
	assert_eq(result.reason, "SESSION_REVOKED")
	assert_eq(ended, ["deletion"])

	line.sent.clear()
	clock.advance(3600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(line.sent.size(), 0)


func test_says_that_the_account_is_gone_and_founds_no_base() -> void:
	var old := sessions.find_session("line")
	await account.delete()
	let_phone_sleep(15 * SECONDS_PER_DAY)
	line.sent.clear()

	for time: int in 2:
		assert_eq((await client.sign_in()).reason, FourXResult.ACCOUNT_DELETED)
		assert_false(client.is_signed_in())
	assert_eq(line.sent_to("/bases").size(), 0)
	assert_eq(sessions.find_session("line").base_id, old.base_id)
	assert_eq(ended, [])

	restart()
	assert_eq((await client.sign_in()).reason, FourXResult.ACCOUNT_DELETED)
	client.sign_out()
	assert_true((await client.sign_in()).ok)
	assert_ne(sessions.find_session("line").base_id, old.base_id)
	assert_ne(sessions.find_session("line").account_id, old.account_id)


## The answer that said "new account" got lost, and the one after it says "known account".
func test_says_so_also_when_the_first_answer_got_lost() -> void:
	await account.delete()
	let_phone_sleep(15 * SECONDS_PER_DAY)
	# So that the first request is the one with the secret.
	var session := sessions.find_session("line")
	session.refresh_token = ""
	sessions.save_session("line", session)
	line.sent.clear()
	line.lost_answers = 1
	_start(client.sign_in)
	clock.advance(5)

	assert_eq(results[0].reason, FourXResult.ACCOUNT_DELETED)
	assert_eq(line.sent_to("/auth/sign-in").size(), 2)
	assert_eq(line.sent.size(), 2)


func test_ends_when_the_day_comes_while_playing() -> void:
	await account.delete()
	await client.sign_in()
	_look()
	server.skip(15 * SECONDS_PER_DAY)
	_start(client.upgrade.bind("barracks"))
	clock.advance(1)

	assert_eq(results[0].reason, FourXResult.ACCOUNT_DELETED)
	assert_eq(ended, [FourXResult.ACCOUNT_DELETED])
	assert_false(client.is_signed_in())


## The secret has a new account by then, and that must not be the one that is kept or deleted.
func test_it_is_too_late_to_keep_it_after_the_day() -> void:
	await account.delete()
	await client.sign_in()
	_look()
	server.skip(15 * SECONDS_PER_DAY)
	var result := await account.keep()

	assert_eq(result.reason, FourXResult.ACCOUNT_DELETED)
	assert_eq(ended, [FourXResult.ACCOUNT_DELETED])
	assert_eq(line.sent_to("/deletion")[-1].method, "DELETE")
	assert_eq(line.sent_to("/deletion").size(), 2)


## The server does it a little after the date.
func test_can_be_kept_up_to_the_last_moment() -> void:
	await account.delete()
	await client.sign_in()
	server.skip(SECONDS_TO_WAIT + 3)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()

	assert_true(account.is_to_be_deleted())
	assert_eq(account.time_until_deletion(), 0.0)
	assert_true((await account.keep()).ok)
	assert_false(account.is_to_be_deleted())


## Without a server that has any, so that the answers are in the test's hands.
func test_tells_apart_a_deletion_that_the_server_fails_to_answer() -> void:
	var connection := ScriptedConnection.new()
	var other := FourXClient.new(
		connection, FourXPackFolder.new(PACK_FOLDER), SessionMemory.new(), clock
	)
	add_child_autofree(other)
	other.session_ended.connect(func(reason: String) -> void: ended.append(reason))
	_start(other.sign_in)
	connection.answer(201, {"accountId": "a", "accessToken": "a-1", "refreshToken": "r-1"})
	connection.answer(201, BaseViews.EMPTY)
	connection.answer(200, NO_VIP)
	_start(other.account.delete)
	connection.answer(500, {"error": "INTERNAL"})
	clock.advance(2)
	connection.answer(401, {"error": "SESSION_REVOKED", "reason": "ban"})
	connection.answer(403, {"error": "ACCOUNT_BANNED"})

	assert_eq(results[1].reason, "ACCOUNT_BANNED")
	assert_eq(ended, ["ACCOUNT_BANNED"])


## The courier gives up on tokens after two new ones, and hands on what the server says then.
func test_signs_out_also_when_new_tokens_did_not_help() -> void:
	var connection := ScriptedConnection.new()
	var other := FourXClient.new(
		connection, FourXPackFolder.new(PACK_FOLDER), SessionMemory.new(), clock
	)
	add_child_autofree(other)
	_start(other.sign_in)
	connection.answer(201, {"accessToken": "a-1", "refreshToken": "r-1"})
	connection.answer(201, BaseViews.EMPTY)
	connection.answer(200, NO_VIP)
	_start(other.account.delete)
	connection.answer(401, {"error": "ACCESS_TOKEN_EXPIRED"})
	connection.answer(200, {"accessToken": "a-2", "refreshToken": "r-2"})
	connection.answer(401, {"error": "UNAUTHORIZED"})
	connection.answer(200, {"accessToken": "a-3", "refreshToken": "r-3"})
	connection.answer_nothing()
	clock.advance(2)
	connection.answer(401, {"error": "SESSION_REVOKED", "reason": "deletion"})

	assert_true(results[1].ok)
	assert_false(other.is_signed_in())


## Whoever tapped twice and lost the answer comes back with the first result, and stays.
func test_the_second_of_two_results_ends_no_new_session() -> void:
	line.lost_answers = 1
	_start(_delete_and_come_back)
	_start(account.delete)
	clock.advance(5)

	assert_eq(results.size(), 2)
	assert_true(results[0].ok and results[1].ok)
	assert_true(client.is_signed_in())


func _delete_and_come_back() -> FourXResult:
	await account.delete()
	return await client.sign_in()


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	account.is_known()
	clock.advance(0)


## Starts without waiting, so that the test can go on.
func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
