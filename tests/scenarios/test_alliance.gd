extends "scenario_test.gd"
## Founding an alliance and leaving it, and two players who want the same name.

const WAIT_SECONDS := 20

## Godot takes most of these for no spaces.
const JAVASCRIPT_SPACES := "\v\u00a0\u3000\u2003\ufeff The Hall \t\n\u2029"


func test_founds_an_alliance_and_leaves_it() -> void:
	await client.sign_in()
	await _look()
	assert_null(client.alliance.mine())
	assert_eq(client.alliance.missing_for_founding("The Hall", "HALL"), [])
	assert_true((await client.alliance.found(JAVASCRIPT_SPACES, "Hall")).ok)

	var mine := client.alliance.mine()
	assert_eq([mine.name, mine.tag, mine.description], ["The Hall", "Hall", ""])
	assert_eq(mine.members.size(), 1)
	assert_eq(mine.members[0].base_id, mine.leader_id)
	assert_eq(mine.members[0].joined_ms, clock.wall_ms())
	assert_string_starts_with(mine.members[0].name, "Base-")
	assert_false(client.alliance.is_ally(mine.leader_id))

	assert_true((await client.alliance.leave()).ok)
	assert_null(client.alliance.mine())


func test_the_map_shows_the_tag_right_after_founding() -> void:
	await client.sign_in()
	await _look_at_home()
	assert_eq(_own_on_the_map().alliance_tag, "")
	await client.alliance.found("The Hall", "HALL")
	await _look_at_home()
	assert_eq(_own_on_the_map().alliance_tag, "HALL")
	await client.alliance.leave()
	await _look_at_home()
	assert_eq(_own_on_the_map().alliance_tag, "")


func test_has_to_wait_after_leaving() -> void:
	await client.sign_in()
	await _look()
	await client.alliance.found("The Hall", "HALL")
	await _expect_refusal_to_found("Other", "OTH", "ALREADY_IN_ALLIANCE")
	await pass_time(5)
	await client.alliance.leave()
	assert_eq((await client.alliance.leave()).reason, "NOT_IN_ALLIANCE")

	await _expect_refusal_to_found("The Hall", "HALL", "ALLIANCE_COOLDOWN")
	assert_eq(client.alliance.missing_for_founding("The Hall", "HALL")[0].needed, WAIT_SECONDS)
	await pass_time(WAIT_SECONDS - 0.1)
	await _expect_refusal_to_found("The Hall", "HALL", "ALLIANCE_COOLDOWN")
	await pass_time(0.1)
	assert_eq(client.alliance.missing_for_founding("The Hall", "HALL"), [])
	assert_true((await client.alliance.found("The Hall", "HALL")).ok, "it is free again")


func test_the_wait_is_not_known_after_a_restart() -> void:
	await client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await client.alliance.leave()
	restart()
	await client.sign_in()
	await _look()
	assert_eq(client.alliance.missing_for_founding("The Hall", "HALL"), [])

	var result := await client.alliance.found("The Hall", "HALL")
	assert_eq(result.reason, "ALLIANCE_COOLDOWN")


## What a name or a tag is refused for doesn't change anything, so one base can try them all.
func test_refuses_a_name_or_a_tag_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _look()
	await _expect_refusal_to_found("", "HALL", "BAD_REQUEST")
	await _expect_refusal_to_found("a".repeat(65), "HALL", "BAD_REQUEST")
	await _expect_refusal_to_found("  " + "a".repeat(63), "HALL", "BAD_REQUEST")
	await _expect_refusal_to_found("😀".repeat(65), "HALL", "BAD_REQUEST")
	await _expect_refusal_to_found("", "a".repeat(65), "BAD_REQUEST")
	await _expect_refusal_to_found(" \u3000", "a".repeat(65), "BAD_REQUEST")
	await _expect_refusal_to_found(" \u3000", "!", "INVALID_NAME")
	for tag: String in [
		"", "A", "ABCDE", "a".repeat(64), "A B", " AB", "AB ", "AB\n", "A-B", "A_B", "😀😀", "²³"
	]:
		await _expect_refusal_to_found("The Hall", tag, "INVALID_TAG")


## The client doesn't look for banned words, so the server's place for them in its order shows here.
func test_refuses_what_the_pack_bans_in_the_engines_order() -> void:
	await client.sign_in()
	await _look()
	for order: Array in [
		["Administration", "!", "NAME_NOT_ALLOWED"],
		[" booo ", "boo", "NAME_NOT_ALLOWED"],
		["  ", "boo", "INVALID_NAME"],
		["The Hall", "BOOOO", "INVALID_TAG"],
		["The Hall", "BoO", "TAG_NOT_ALLOWED"],
	]:
		var alliance_name: String = order[0]
		var tag: String = order[1]
		var reason: String = order[2]
		assert_eq((await client.alliance.found(alliance_name, tag)).reason, reason)

	# Everything goes in a name but banned words, and a tag may have the letters of any script.
	assert_true((await client.alliance.found("😀".repeat(64), "𠮷Я٣é")).ok)
	assert_eq(client.alliance.mine().tag, "𠮷Я٣é")


func test_being_in_one_goes_before_the_name() -> void:
	await client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await _expect_refusal_to_found("a".repeat(65), "HALL", "BAD_REQUEST")
	await _expect_refusal_to_found(" ", "!", "ALREADY_IN_ALLIANCE")
	await client.alliance.leave()
	await _expect_refusal_to_found("a".repeat(65), "HALL", "BAD_REQUEST")
	await _expect_refusal_to_found(" ", "!", "ALLIANCE_COOLDOWN")


func test_two_players_want_the_same_name() -> void:
	await client.sign_in()
	var other := join()
	await other.client.sign_in()
	await client.alliance.found("Élan Ünal", "ÄB1")
	await _expect_taken(other.client, " éLAN üNAL ", "ÄB2", "NAME_TAKEN")
	await _expect_taken(other.client, "Other", "äb1", "TAG_TAKEN")
	await _expect_taken(other.client, "élan ünal", "äb1", "NAME_TAKEN")

	other.client.map.is_known()
	await pass_time(0.5)
	var seen := other.client.map.bases_in(client.map.home())[0]
	assert_eq(seen.alliance_tag, "ÄB1")
	assert_false(other.client.alliance.is_ally(seen.id))

	# Nobody is left in it, so both are free at once.
	await client.alliance.leave()
	assert_true((await other.client.alliance.found("élan ünal", "äb1")).ok)


func test_the_next_member_leads_when_the_leader_leaves() -> void:
	await client.sign_in()
	var other := join()
	await other.client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await pass_time(5)
	await let_into_alliance(other, client, line)
	await pass_time(30)
	await _look()
	var founder := client.alliance.mine().members[0]
	var joined := client.alliance.mine().members[1]
	assert_eq([founder.is_own, joined.is_own], [true, false])
	assert_eq(joined.joined_ms - founder.joined_ms, 5000)
	assert_true(client.alliance.is_ally(joined.base_id))

	await client.alliance.leave()
	assert_false(client.alliance.is_ally(joined.base_id))
	await _look_at_alliance_of(other.client)
	var left := other.client.alliance.mine()
	assert_eq([left.leader_id, left.members.size()], [joined.base_id, 1])
	assert_true(left.members[0].is_own)
	# Somebody is still in it, so the name isn't free.
	await pass_time(WAIT_SECONDS)
	await _expect_taken(client, "The Hall", "TWO", "NAME_TAKEN")

	await other.client.alliance.leave()
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)


func test_no_lost_answer_founds_or_leaves_twice() -> void:
	await client.sign_in()
	await _look()
	line.lost_answers = 1
	start(client.alliance.found.bind("The Hall", "HALL"))
	await pass_time(1)
	assert_true(results[0].ok)
	var alliance_id := client.alliance.mine().id
	assert_eq(client.alliance.missing_for_founding("Other", "OTH")[0].reason, "ALREADY_IN_ALLIANCE")
	assert_ne(alliance_id, "")

	line.lost_answers = 1
	start(client.alliance.leave)
	await pass_time(1)
	assert_true(results[1].ok)
	assert_null(client.alliance.mine())


## Both kept answers are what they were, whatever has happened in between.
func test_the_same_key_gives_the_same_answer() -> void:
	await client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await client.alliance.leave()
	for order: RequestScript in line.sent.filter(_is_order):
		assert_true((await line.send(order)).is_ok())
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _look()
	assert_null(client.alliance.mine())


func test_shows_a_new_name_of_the_player_in_the_alliance() -> void:
	await client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await client.profile.set_avatar("second")
	await client.profile.set_motto("For the hall")
	await _look()
	client.alliance.is_known()
	await pass_time(0)

	var me := client.alliance.mine().members[0]
	assert_eq([me.avatar, me.motto], ["second", "For the hall"])


## The engine adds amounts up from the last time it saved the base, and that shows in the last
## digit: it would be 297 if founding and leaving saved it.
func test_an_alliance_does_not_save_the_base() -> void:
	await client.sign_in()
	await client.upgrade("woodcutter")
	await pass_time(61)
	await client.alliance.found("The Hall", "HALL")
	await pass_time(1)
	await client.alliance.leave()
	await pass_time(22)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	assert_eq(client.amount_of("wood"), 298)


func _look() -> void:
	await _look_at_alliance_of(client)


func _look_at_alliance_of(player: FourXClient) -> void:
	player.alliance.is_known()
	await pass_time(0)
	assert_true(player.alliance.is_known())


func _look_at_home() -> void:
	client.map.is_known()
	await pass_time(0.5)


func _own_on_the_map() -> FourXMapBase:
	return client.map.bases_in(client.map.home())[0]


## The server refuses for the first thing that the client said was missing.
func _expect_refusal_to_found(alliance_name: String, tag: String, reason: String) -> void:
	var missing := client.alliance.missing_for_founding(alliance_name, tag)
	var result := await client.alliance.found(alliance_name, tag)

	assert_eq(result.reason, reason, "%s, %s" % [alliance_name, tag])
	assert_eq(reasons(missing).slice(0, 1), [reason], "%s, %s" % [alliance_name, tag])


## Only the server knows about the others.
func _expect_taken(player: FourXClient, alliance_name: String, tag: String, reason: String) -> void:
	assert_eq(player.alliance.missing_for_founding(alliance_name, tag), [])
	assert_eq((await player.alliance.found(alliance_name, tag)).reason, reason)


func _is_order(request: RequestScript) -> bool:
	return "/alliance" in request.path and request.is_action()
