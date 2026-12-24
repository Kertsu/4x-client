extends "scenario_test.gd"
## Leading an alliance: describing it, sending its other member away, handing it over and ending it.

const WAIT_SECONDS := 20
const SECONDS_UNTIL_SEEN := 30

## Of the right form, and nobody has it.
const NOBODY := "12345678-1234-4123-8123-123456789abc"

const LONGEST := 500

var other: OtherPlayer


func test_describes_the_alliance() -> void:
	await _start()
	var text := '  We meet at eight.\r\n\n\t- "Bring" wood \\ 木 😀\v\u2028 '
	assert_true((await client.alliance.set_description(text)).ok)
	assert_eq(client.alliance.mine().description, text)
	var lookup := await other.client.alliance.look_up(client.alliance.mine().id)
	assert_eq(lookup.alliance.description, text)

	# Nobody looks for banned words in it.
	assert_true((await client.alliance.set_description("booo")).ok)
	assert_true((await client.alliance.set_description("")).ok)
	assert_eq(client.alliance.mine().description, "")


func test_a_description_has_a_longest_length() -> void:
	await _start()
	for text: String in ["a".repeat(LONGEST), "😀".repeat(LONGEST / 2), "木".repeat(LONGEST)]:
		assert_eq(client.alliance.missing_for_describing(text), [])
		assert_true((await client.alliance.set_description(text)).ok)
		assert_eq(client.alliance.mine().description, text)
	for text: String in [
		"a".repeat(LONGEST + 1), " ".repeat(LONGEST + 1), "a" + "😀".repeat(LONGEST / 2)
	]:
		await _expect_refusal_to_describe(client, text, "DESCRIPTION_TOO_LONG")


func test_only_the_leader_describes() -> void:
	await _start()
	var too_long := "a".repeat(LONGEST + 1)
	await _expect_refusal_to_describe(other.client, "Mine", "NOT_IN_ALLIANCE")
	await let_into_alliance(other, client)
	await _look_later(other.client)
	await _expect_refusal_to_describe(other.client, "Mine", "NOT_PERMITTED")
	await _expect_refusal_to_describe(other.client, too_long, "NOT_PERMITTED")


func test_sends_a_member_away() -> void:
	await _start_together()
	await _look_at_the_map(other.client)
	assert_eq(_tag_on_the_map(other.client), "HALL")
	assert_true((await client.alliance.kick(_other_id())).ok)
	assert_eq(client.alliance.mine().members.size(), 1)
	assert_false(client.alliance.is_ally(_other_id()))

	assert_true(other.client.alliance.is_ally(_own_id()), "nobody has told them yet")
	await _look_later(other.client)
	assert_null(other.client.alliance.mine())
	assert_false(other.client.alliance.is_ally(_own_id()))
	await _look_at_the_map(other.client)
	assert_eq(_tag_on_the_map(other.client), "")
	# The engine writes no report about it. There is only the one about joining.
	other.client.reports.is_known()
	await pass_time(0)
	assert_eq(other.client.reports.all().size(), 1)
	assert_eq(other.client.reports.all()[0].kind, "alliance.memberJoined")


func test_whoever_was_sent_away_waits() -> void:
	await _start_together()
	await client.alliance.kick(_other_id())
	var joining := other.client.alliance
	var hall := client.alliance.mine().id
	assert_eq((await joining.ask_to_join(hall)).reason, "ALLIANCE_COOLDOWN")
	assert_eq((await joining.found("Other", "OTH")).reason, "ALLIANCE_COOLDOWN")
	# They didn't leave by themselves, so the client can't tell it before.
	assert_eq(joining.missing_for_asking(), [])
	await pass_time(WAIT_SECONDS - 0.1)
	assert_eq((await joining.ask_to_join(hall)).reason, "ALLIANCE_COOLDOWN")
	await pass_time(0.1)
	assert_true((await joining.ask_to_join(hall)).ok)
	assert_true((await client.alliance.approve(_other_id())).ok)


func test_refuses_what_is_no_other_member_in_the_engines_order() -> void:
	await _start()
	for player: FourXClient in [other.client, client]:
		for order: Callable in [player.alliance.kick, player.alliance.hand_over_to]:
			await _expect_reason(order.bind("nobody"), "BAD_REQUEST")
	for order: Callable in [other.client.alliance.kick, other.client.alliance.hand_over_to]:
		await _expect_reason(order.bind(NOBODY), "NOT_IN_ALLIANCE")

	await let_into_alliance(other, client)
	for order: Callable in [other.client.alliance.kick, other.client.alliance.hand_over_to]:
		for base_id: String in [_own_id(), _other_id(), NOBODY]:
			await _expect_reason(order.bind(base_id), "NOT_PERMITTED")
	for order: Callable in [client.alliance.kick, client.alliance.hand_over_to]:
		for base_id: String in [_own_id(), NOBODY]:
			await _expect_reason(order.bind(base_id), "UNKNOWN_MEMBER")
	assert_eq(client.alliance.mine().members.size(), 2)


func test_hands_the_alliance_over() -> void:
	await _start_together()
	assert_true((await client.alliance.hand_over_to(_other_id())).ok)
	var mine := client.alliance.mine()
	assert_eq(mine.leader_id, _other_id())
	assert_eq([mine.members[0].base_id, mine.members[1].base_id], [_own_id(), _other_id()])

	await _expect_refusal_to_describe(client, "Mine", "NOT_PERMITTED")
	assert_eq((await client.alliance.kick(_other_id())).reason, "NOT_PERMITTED")
	assert_eq((await client.alliance.hand_over_to(_other_id())).reason, "NOT_PERMITTED")
	assert_eq((await client.alliance.disband()).reason, "NOT_PERMITTED")

	assert_true((await other.client.alliance.set_description("Mine now")).ok)
	assert_true((await other.client.alliance.kick(_own_id())).ok)
	await _look_later(client)
	assert_null(client.alliance.mine())


func test_ends_the_alliance() -> void:
	await _start_together()
	assert_eq((await other.client.alliance.disband()).reason, "NOT_PERMITTED")
	var hall := client.alliance.mine().id
	assert_true((await client.alliance.disband()).ok)
	assert_null(client.alliance.mine())
	assert_eq((await client.alliance.look_up(hall)).reason, "UNKNOWN_ALLIANCE")
	assert_eq((await client.alliance.disband()).reason, "NOT_IN_ALLIANCE")

	var missing := client.alliance.missing_for_founding("The Hall", "HALL")
	assert_eq([missing[0].reason, missing[0].needed], ["ALLIANCE_COOLDOWN", WAIT_SECONDS])
	for player: FourXClient in [client, other.client]:
		assert_eq((await player.alliance.found("The Hall", "HALL")).reason, "ALLIANCE_COOLDOWN")
	await pass_time(WAIT_SECONDS)
	assert_eq(client.alliance.missing_for_founding("The Hall", "HALL"), [])
	assert_true((await other.client.alliance.found("The Hall", "HALL")).ok, "its name is free")


func test_no_lost_answer_does_anything_twice() -> void:
	await _start_together()
	await _lose_the_answer_to(client.alliance.set_description.bind("Come in"))
	assert_eq(client.alliance.mine().description, "Come in")
	# Without its key, the second try would come from somebody who doesn't lead it any more.
	await _lose_the_answer_to(client.alliance.hand_over_to.bind(_other_id()))
	assert_eq(client.alliance.mine().leader_id, _other_id())

	await _look_later(other.client)
	await _lose_the_answer_to(other.client.alliance.kick.bind(_own_id()), other.line)
	assert_eq(other.client.alliance.mine().members.size(), 1)
	await _lose_the_answer_to(other.client.alliance.disband, other.line)
	assert_null(other.client.alliance.mine())


## The answers are what they were, whatever has happened in between, and nothing happens again.
func test_the_same_key_gives_the_same_answer() -> void:
	await _start_together()
	await client.alliance.set_description("First")
	await client.alliance.set_description("Second")
	await client.alliance.kick(_other_id())
	await pass_time(WAIT_SECONDS)
	await let_into_alliance(other, client)
	await client.alliance.hand_over_to(_other_id())
	for order: RequestScript in line.sent.filter(_is_leading):
		assert_true((await line.send(order)).is_ok())

	await _look_later(client)
	var mine := client.alliance.mine()
	assert_eq([mine.description, mine.members.size()], ["Second", 2])
	assert_eq(mine.leader_id, _other_id())


## It would be 297 if one of these saved the base, see `test_alliance.gd`.
func test_leading_does_not_save_the_base() -> void:
	await _start()
	await client.upgrade("woodcutter")
	await pass_time(61)
	await client.alliance.set_description("Come in")
	await pass_time(1)
	await client.alliance.disband()
	await pass_time(22)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	assert_eq(client.amount_of("wood"), 298)


## The player leads an alliance, and another one is there.
func _start() -> void:
	await client.sign_in()
	other = join()
	await other.client.sign_in()
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	# Two who came in at the same moment are in any order on the engine.
	await pass_time(1)


## The other one is in it, too, and knows it.
func _start_together() -> void:
	await _start()
	await let_into_alliance(other, client)
	await _look_later(other.client)
	assert_true(other.client.alliance.is_ally(_own_id()))


## Long enough for the client to look for what others did.
func _look_later(player: FourXClient) -> void:
	await pass_time(SECONDS_UNTIL_SEEN)
	player.alliance.is_known()
	await pass_time(0)


func _look_at_the_map(player: FourXClient) -> void:
	player.map.is_known()
	await pass_time(0.5)


func _tag_on_the_map(player: FourXClient) -> String:
	return player.map.bases_in(player.map.home())[0].alliance_tag


func _lose_the_answer_to(order: Callable, on_line: Line = line) -> void:
	on_line.lost_answers = 1
	results.clear()
	start(order)
	await pass_time(1)
	assert_true(results[0].ok, results[0].reason)


func _expect_reason(order: Callable, reason: String) -> void:
	var result: FourXResult = await order.call()
	assert_eq(result.reason, reason)


## The server refuses for the first thing that the client said was missing.
func _expect_refusal_to_describe(player: FourXClient, text: String, reason: String) -> void:
	assert_eq(reasons(player.alliance.missing_for_describing(text)).slice(0, 1), [reason])
	assert_eq((await player.alliance.set_description(text)).reason, reason)


func _is_leading(request: RequestScript) -> bool:
	return request.path.get_slice("/alliance/", 1) in ["description", "kick", "leader"]


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _other_id() -> String:
	return other.sessions.find_session("line").base_id
