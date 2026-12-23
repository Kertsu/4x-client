extends "scenario_test.gd"
## Asking to join an alliance, and letting others in or not.

const WAIT_SECONDS := 20
const SECONDS_UNTIL_SEEN := 10
## Until an account is deleted.
const SECONDS_TO_WAIT := 14 * SECONDS_PER_DAY

## Of the right form, and nobody has it.
const NOBODY := "12345678-1234-4123-8123-123456789abc"
const ZEROS := "00000000-0000-0000-0000-000000000000"

var other: OtherPlayer


func test_is_let_in() -> void:
	await _found_with_other()
	assert_eq(other.client.alliance.missing_for_asking(), [])
	assert_true((await other.client.alliance.ask_to_join(_alliance_id())).ok)
	assert_eq(other.client.alliance.asked(), _alliance_id())
	assert_null(other.client.alliance.mine())

	var asked_ms := clock.wall_ms()
	await _look_at_requests()
	var request := client.alliance.requests()[0]
	assert_eq([request.base_id, request.name], [_other_id(), other.client.profile.name()])
	assert_eq([request.avatar, request.frame, request.motto], ["second", "border", "Hello"])
	assert_eq(request.asked_ms, asked_ms)

	assert_true((await client.alliance.approve(request.base_id)).ok)
	assert_eq(client.alliance.requests(), [])
	assert_true(client.alliance.is_ally(_other_id()))
	assert_eq(client.alliance.mine().members[1].joined_ms, clock.wall_ms())

	await _wait_for_news()
	assert_eq(other.client.alliance.asked(), "")
	assert_eq(other.client.alliance.mine().id, _alliance_id())
	assert_true(other.client.alliance.is_ally(_own_id()))


func test_the_map_shows_the_tag_of_who_was_let_in() -> void:
	await _found_with_other()
	await other.client.alliance.ask_to_join(_alliance_id())
	await _look_at_the_map(other.client)
	assert_eq(_tag_on_the_map(other.client), "")
	await client.alliance.approve(_other_id())
	await _wait_for_news()
	await _look_at_the_map(other.client)
	assert_eq(_tag_on_the_map(other.client), "HALL")


func test_is_turned_away_and_asks_again() -> void:
	await _found_with_other()
	await other.client.alliance.ask_to_join(_alliance_id())
	await _look_at_requests()
	assert_true((await client.alliance.reject(_other_id())).ok)
	assert_eq(client.alliance.requests(), [])
	assert_eq((await client.alliance.reject(_other_id())).reason, "UNKNOWN_REQUEST")

	await _wait_for_news()
	assert_eq(other.client.alliance.asked(), "")
	assert_null(other.client.alliance.mine())
	assert_true((await other.client.alliance.ask_to_join(_alliance_id())).ok)
	assert_true((await client.alliance.approve(_other_id())).ok)


func test_takes_the_request_back() -> void:
	await _found_with_other()
	assert_eq((await other.client.alliance.cancel_request()).reason, "UNKNOWN_REQUEST")
	await other.client.alliance.ask_to_join(_alliance_id())
	await _look_at_requests()
	assert_true((await other.client.alliance.cancel_request()).ok)
	assert_eq(other.client.alliance.asked(), "")

	assert_eq((await client.alliance.approve(_other_id())).reason, "UNKNOWN_REQUEST")
	assert_eq(client.alliance.requests(), [])


## Everything is refused in the order in which the engine looks.
func test_refuses_to_ask() -> void:
	await _found_with_other()
	for id: String in ["", "hall", _alliance_id() + " ", "../" + _alliance_id()]:
		await _expect_refusal_to_ask(other.client, id, "BAD_REQUEST")
	await _expect_refusal_to_ask(other.client, NOBODY, "UNKNOWN_ALLIANCE")

	await _expect_refusal_to_ask(client, NOBODY, "UNKNOWN_ALLIANCE")
	assert_eq(reasons(client.alliance.missing_for_asking()), ["ALREADY_IN_ALLIANCE"])
	await _expect_refusal_to_ask(client, _alliance_id(), "ALREADY_IN_ALLIANCE")


func test_has_to_wait_after_leaving() -> void:
	await _found_with_other()
	await let_into_alliance(other, client)
	await other.client.alliance.leave()
	await _expect_refusal_to_ask(other.client, _alliance_id(), "ALLIANCE_COOLDOWN")
	var missing := other.client.alliance.missing_for_asking()
	assert_eq([missing[0].reason, missing[0].needed], ["ALLIANCE_COOLDOWN", WAIT_SECONDS])

	await pass_time(WAIT_SECONDS)
	assert_eq(other.client.alliance.missing_for_asking(), [])
	assert_true((await other.client.alliance.ask_to_join(_alliance_id())).ok)


func test_looks_at_an_alliance_before_asking() -> void:
	await _found_with_other()
	var lookup := await other.client.alliance.look_up(_alliance_id())
	assert_true(lookup.ok)
	assert_eq([lookup.alliance.id, lookup.alliance.tag], [_alliance_id(), "HALL"])
	assert_eq(lookup.alliance.members[0].base_id, _own_id())
	assert_false(lookup.alliance.members[0].is_own)
	assert_true((await client.alliance.look_up(_alliance_id())).alliance.members[0].is_own)

	for id: String in ["", "hall", _alliance_id() + " ", "../" + _alliance_id()]:
		assert_eq((await other.client.alliance.look_up(id)).reason, "BAD_REQUEST", id)
	for id: String in ["a".repeat(100), "a".repeat(101), "Komm! Наш номер: " + _alliance_id()]:
		assert_eq((await other.client.alliance.look_up(id)).reason, "BAD_REQUEST", id)
	for id: String in [NOBODY, ZEROS, "f".repeat(8) + "-ffff-ffff-ffff-" + "f".repeat(12)]:
		assert_eq((await other.client.alliance.look_up(id)).reason, "UNKNOWN_ALLIANCE", id)


func test_who_may_not_decide() -> void:
	await _found_with_other()
	assert_eq((await other.client.alliance.approve(NOBODY)).reason, "NOT_IN_ALLIANCE")
	assert_eq((await other.client.alliance.reject(NOBODY)).reason, "NOT_IN_ALLIANCE")
	assert_eq(reasons(other.client.alliance.missing_for_approving()), ["NOT_IN_ALLIANCE"])
	assert_eq((await other.client.alliance.approve("somebody")).reason, "BAD_REQUEST")
	assert_eq((await client.alliance.approve(NOBODY)).reason, "UNKNOWN_REQUEST")
	assert_eq(client.alliance.missing_for_approving(), [])

	await let_into_alliance(other, client)
	assert_eq((await other.client.alliance.approve(NOBODY)).reason, "NOT_PERMITTED")
	assert_eq((await other.client.alliance.reject(NOBODY)).reason, "NOT_PERMITTED")


func test_founding_an_alliance_ends_the_request() -> void:
	await _found_with_other()
	await other.client.alliance.ask_to_join(_alliance_id())
	await other.client.alliance.found("Other", "OTH")
	assert_eq(other.client.alliance.asked(), "")
	assert_eq((await other.client.alliance.cancel_request()).reason, "UNKNOWN_REQUEST")

	await _look_at_requests()
	assert_eq(client.alliance.requests(), [])
	assert_eq((await client.alliance.approve(_other_id())).reason, "UNKNOWN_REQUEST")


func test_the_request_goes_with_the_alliance() -> void:
	await _found_with_other()
	var alliance_id := _alliance_id()
	await other.client.alliance.ask_to_join(alliance_id)
	await client.alliance.leave()
	await _wait_for_news()
	assert_eq(other.client.alliance.asked(), "")
	assert_null(other.client.alliance.mine())
	assert_eq((await other.client.alliance.look_up(alliance_id)).reason, "UNKNOWN_ALLIANCE")


func test_the_request_goes_with_the_account() -> void:
	await _found_with_other()
	await other.client.alliance.ask_to_join(_alliance_id())
	await other.client.account.delete()
	skip(SECONDS_TO_WAIT - 5)
	await run_maintenance()
	await _look_at_requests()
	assert_eq(client.alliance.requests().size(), 1)

	skip(10)
	await run_maintenance()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _look_at_requests()
	assert_eq(client.alliance.requests(), [])
	assert_eq((await client.alliance.approve(_other_id())).reason, "UNKNOWN_REQUEST")


func test_no_lost_answer_asks_or_decides_twice() -> void:
	await _found_with_other()
	other.line.lost_answers = 1
	start(other.client.alliance.ask_to_join.bind(_alliance_id()))
	await pass_time(1)
	other.line.lost_answers = 1
	start(other.client.alliance.cancel_request)
	await pass_time(1)
	await other.client.alliance.ask_to_join(_alliance_id())
	line.lost_answers = 1
	start(client.alliance.reject.bind(_other_id()))
	await pass_time(1)
	await other.client.alliance.ask_to_join(_alliance_id())
	line.lost_answers = 1
	start(client.alliance.approve.bind(_other_id()))
	await pass_time(1)

	for result: FourXResult in results:
		assert_true(result.ok, result.reason)
	assert_eq(results.size(), 4)
	assert_true(client.alliance.is_ally(_other_id()))


## The engine keeps what it answered, whatever has happened in between.
func test_the_same_key_gives_the_same_answer() -> void:
	await _found_with_other()
	await other.client.alliance.ask_to_join(_alliance_id())
	await other.client.alliance.cancel_request()
	await let_into_alliance(other, client)
	for player_line: Line in lines:
		for order: RequestScript in player_line.sent.filter(_is_order):
			assert_true((await player_line.send(order)).is_ok())
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.alliance.is_known()
	await pass_time(0)
	assert_eq(client.alliance.mine().members.size(), 2)


## Like founding in `test_alliance.gd`: it would be 297 if asking and taking it back saved the base.
func test_asking_does_not_save_the_base() -> void:
	await _found_with_other()
	await other.client.upgrade("woodcutter")
	await pass_time(61)
	await other.client.alliance.ask_to_join(_alliance_id())
	await pass_time(1)
	await other.client.alliance.cancel_request()
	await pass_time(22)
	other.client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	assert_eq(other.client.amount_of("wood"), 298)


func _found_with_other() -> void:
	await client.sign_in()
	other = join()
	await other.client.sign_in()
	await other.client.profile.set_avatar("second")
	await other.client.profile.set_frame("border")
	await other.client.profile.set_motto("Hello")
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	# Two who came in at the same moment are in any order on the engine.
	await pass_time(1)


func _alliance_id() -> String:
	return client.alliance.mine().id


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _other_id() -> String:
	return other.sessions.find_session("line").base_id


## The list comes first, and then the profile.
func _look_at_requests() -> void:
	client.alliance.requests()
	await pass_time(0)
	client.alliance.requests()
	await pass_time(0.1)


## The other player hears of what was decided without an order of their own.
func _wait_for_news() -> void:
	await pass_time(SECONDS_UNTIL_SEEN)
	other.client.alliance.asked()
	await pass_time(0)


func _look_at_the_map(player: FourXClient) -> void:
	player.map.is_known()
	await pass_time(0.5)


func _tag_on_the_map(player: FourXClient) -> String:
	return player.map.bases_in(player.map.home())[0].alliance_tag


func _expect_refusal_to_ask(player: FourXClient, alliance_id: String, reason: String) -> void:
	assert_eq((await player.alliance.ask_to_join(alliance_id)).reason, reason, alliance_id)


func _is_order(request: RequestScript) -> bool:
	return "/alliance" in request.path and request.is_action()
