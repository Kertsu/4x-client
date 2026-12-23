extends "scenario_test.gd"
## What a player shows of themselves, and two players who want the same name.

const SECONDS_BETWEEN_NAMES := 90
## The storehouse gives the right to rename, for as long as it has its first level.
const SECONDS_TO_BUILD := 10

## Most of these Godot doesn't take for spaces.
const JAVASCRIPT_SPACES := "\v\u00a0\u3000\u2003\ufeff Rex \t\n\u2029"


func test_a_new_player_has_what_is_free() -> void:
	await client.sign_in()
	await _look()
	assert_string_starts_with(client.profile.name(), "Base-")
	assert_eq([client.profile.avatar(), client.profile.frame()], ["first", ""])
	assert_eq(client.profile.motto(), "")
	assert_eq(_unlocked(), ["first", "second", "border"])


func test_refuses_a_name_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _look()
	await _expect_no_name("ab", "RENAME_NOT_ALLOWED")
	await _expect_no_name("Rex", "RENAME_NOT_ALLOWED")
	await client.upgrade("storehouse")
	await pass_time(SECONDS_TO_BUILD)
	await _expect_no_name("Rex!", "INVALID_NAME")
	await _expect_no_name("Rex", "INSUFFICIENT_ITEMS")

	assert_true((await client.train("carrier", 25)).ok)
	await _expect_no_name("Rex", "INSUFFICIENT_RESOURCES")
	assert_string_starts_with(client.profile.name(), "Base-")


func test_a_new_name_is_paid_and_has_to_wait_for_the_next() -> void:
	await _start_with_the_right()
	var wood := client.amount_of("wood")
	assert_eq(client.profile.missing_for_rename("Rex"), [])
	assert_true((await client.profile.rename("  Rex ")).ok)
	assert_eq(client.profile.name(), "Rex")
	assert_eq(client.amount_of("wood"), wood - 25)
	assert_eq(client.items_of("name-tag"), 2)

	# It is the same, so it is free and always allowed.
	assert_eq(client.profile.missing_for_rename("Rex\u00a0"), [])
	assert_true((await client.profile.rename("Rex\u00a0")).ok)
	assert_eq(client.items_of("name-tag"), 2)
	assert_eq(await _names_counted(), 1)

	await _expect_no_name("REX", "RENAME_COOLDOWN")
	assert_eq(client.profile.missing_for_rename("REX")[0].needed, SECONDS_BETWEEN_NAMES)
	await pass_time(SECONDS_BETWEEN_NAMES - 0.1)
	await _expect_no_name("REX", "RENAME_COOLDOWN")
	await pass_time(0.1)
	assert_eq(client.profile.missing_for_rename("REX"), [])
	assert_true((await client.profile.rename("REX")).ok)
	assert_eq(client.items_of("name-tag"), 1)
	assert_eq(await _names_counted(), 2)


func test_the_wait_is_not_known_after_a_restart() -> void:
	await _start_with_the_right()
	await client.profile.rename("Rex")
	restart()
	await client.sign_in()
	await _look()
	assert_eq(client.profile.name(), "Rex")
	assert_eq(client.profile.missing_for_rename("Max"), [])

	assert_eq((await client.profile.rename("Max")).reason, "RENAME_COOLDOWN")


## While a player has to wait, the server says that of every name it would take otherwise.
func test_knows_which_names_the_server_takes() -> void:
	await _start_with_the_right()
	assert_true((await client.profile.rename(JAVASCRIPT_SPACES)).ok)
	assert_eq(client.profile.name(), "Rex")

	for good: String in [
		"Žoë Ünal",
		"Дмитрий",
		"Ελένη",
		"محمد ٣٤",
		"דוד",
		"漢字かなカナ",
		"한국어",
		"𠮷𠮷𠮷𠮷𠮷𠮷𠮷𠮷𠮷𠮷𠮷𠮷",
		"𐐀𐐨𐐀",
		"a  b",
		"_-_",
		"123",
		"ǅabªº",
	]:
		await _expect_no_name(good, "RENAME_COOLDOWN")
	for bad: String in [
		"",
		"   ",
		"ab",
		"\u00a0ab\u00a0",
		"1234567890123",
		"Zoe\u0308",
		"नमस्ते",
		"ไก่ๆ๕",
		"a\u00a0b",
		"a\u200bb",
		"\u200babc",
		"\u0085abc",
		"abc\u0085",
		"R\vex",
		"\u0001Rex",
		"Rex.",
		"½Rex",
		"ⅣRex",
		"😀😀😀",
		"x²y",
		"a\tb",
	]:
		await _expect_no_name(bad, "INVALID_NAME")


func test_only_the_server_knows_which_names_are_banned() -> void:
	await _start_with_the_right()
	for banned: String in ["Admin", " ADMINA", "my Boo", "xB00x", "КНЯЗЬ Я"]:
		assert_eq(client.profile.missing_for_rename(banned), [])
		assert_eq((await client.profile.rename(banned)).reason, "NAME_NOT_ALLOWED", banned)
	assert_eq(client.items_of("name-tag"), 3)

	assert_true((await client.profile.rename("An admin")).ok)
	# The wait for the next name comes after that, and so does its price.
	assert_eq((await client.profile.rename("Admin")).reason, "NAME_NOT_ALLOWED")


func test_a_perk_gives_the_right_until_it_ends() -> void:
	await client.sign_in()
	await _get_the_items()
	await _look()
	await _expect_no_name("Rex", "RENAME_NOT_ALLOWED")
	assert_true((await client.use_item("herald")).ok)
	await pass_time(59.9)
	assert_eq(client.profile.missing_for_rename("Rex"), [])
	assert_eq((await client.profile.rename("Boo")).reason, "NAME_NOT_ALLOWED")

	await pass_time(0.1)
	await _expect_no_name("Rex", "RENAME_NOT_ALLOWED")


func test_two_players_can_not_have_the_same_name() -> void:
	await _start_with_the_right()
	var other := join()
	await _start_with_the_right(other.client)
	assert_true((await client.profile.rename("Žoë Σ")).ok)
	for same: String in ["Žoë Σ", "žOË σ", " ŽOË Σ\u00a0"]:
		assert_eq(other.client.profile.missing_for_rename(same), [])
		assert_eq((await other.client.profile.rename(same)).reason, "NAME_TAKEN")
	assert_eq((await other.client.profile.rename(client.profile.name() + "x")).reason, "")
	assert_eq(other.client.items_of("name-tag"), 2)

	await pass_time(SECONDS_BETWEEN_NAMES)
	assert_eq((await client.profile.rename("žoë σX")).reason, "NAME_TAKEN")
	assert_true((await client.profile.rename("Max")).ok)
	assert_true((await other.client.profile.rename("žoë σ")).ok, "an old name is free at once")


## Nothing had to be read again before that, because the client knows what it has changed.
func test_the_map_shows_a_new_name_and_picture_at_once() -> void:
	await _start_with_the_right()
	var other := join()
	await other.client.sign_in()
	await _look_at_home(client)
	await client.profile.rename("Rex")
	await client.profile.set_avatar("second")
	await _look_at_home(client)
	var own := _own_on_the_map(client)
	assert_eq([own.name, own.avatar, own.frame], ["Rex", "second", ""])

	await client.profile.set_frame("border")
	await client.profile.set_motto("For the hall")
	await _look_at_home(client)
	own = _own_on_the_map(client)
	assert_eq([own.frame, own.motto], ["border", "For the hall"])
	other.client.map.is_known(client.map.home())
	await pass_time(0.5)
	var seen := other.client.map.bases_in(client.map.home())[0]
	assert_eq([seen.name, seen.avatar, seen.is_own], ["Rex", "second", false])


func test_a_name_whose_answer_got_lost_is_paid_once() -> void:
	await _start_with_the_right()
	line.lost_answers = 1
	start(client.profile.rename.bind("Rex"))
	await pass_time(1)

	assert_true(results[0].ok)
	assert_eq(line.sent.filter(_is_change).size(), 2)
	assert_eq(client.profile.name(), "Rex")
	assert_eq(client.items_of("name-tag"), 2)
	assert_eq(await _names_counted(), 1)


func test_an_item_unlocks_for_good_without_putting_it_on() -> void:
	await client.sign_in()
	await _get_the_items()
	await _look()
	assert_eq((await client.profile.set_avatar("plain")).reason, "COSMETIC_LOCKED")
	assert_eq((await client.profile.set_frame("laurel")).reason, "COSMETIC_LOCKED")
	await _expect_refusal("use_item", ["plain-picture", 2], "INVALID_COUNT")
	await _expect_refusal("use_item", ["plain-picture", 3], "INVALID_COUNT")
	assert_true((await client.use_item("plain-picture")).ok)
	assert_true(client.profile.is_avatar_unlocked("plain"))
	assert_eq(client.profile.avatar(), "first")
	assert_true((await client.profile.set_avatar("plain")).ok)
	assert_eq(client.profile.avatar(), "plain")

	await _expect_refusal("use_item", ["plain-picture", 1], "ALREADY_UNLOCKED")
	assert_eq(client.items_of("plain-picture"), 1, "a refused item isn't spent")
	line.lost_answers = 1
	start(client.use_item.bind("laurel-frame"))
	await pass_time(1)
	assert_true(results[0].ok)
	assert_true((await client.profile.set_frame("laurel")).ok)
	# There is none left, and the engine doesn't get that far.
	await _expect_refusal("use_item", ["laurel-frame", 1], "ALREADY_UNLOCKED")

	restart()
	await client.sign_in()
	await _look()
	assert_eq(_unlocked(), ["plain", "first", "second", "border", "laurel"])
	assert_eq([client.profile.avatar(), client.profile.frame()], ["plain", "laurel"])


func test_a_picture_a_frame_and_a_motto_are_free() -> void:
	await client.sign_in()
	await _look()
	assert_true((await client.profile.set_avatar("second")).ok)
	assert_true((await client.profile.set_frame("border")).ok)
	assert_true((await client.profile.set_motto(" Für \v\u0001alle \n😀")).ok)
	assert_eq([client.profile.avatar(), client.profile.frame()], ["second", "border"])
	assert_eq(client.profile.motto(), " Für \v\u0001alle \n😀")

	assert_eq((await client.profile.set_avatar("")).reason, "BAD_REQUEST")
	assert_eq((await client.profile.set_avatar("border")).reason, "UNKNOWN_COSMETIC")
	assert_eq((await client.profile.set_frame("second")).reason, "UNKNOWN_COSMETIC")
	assert_eq((await client.profile.set_motto("no boos")).reason, "NAME_NOT_ALLOWED")
	assert_true((await client.profile.set_motto("𠮷".repeat(40))).ok)
	assert_eq((await client.profile.set_motto("𠮷".repeat(41))).reason, "INVALID_MOTTO")
	assert_true((await client.profile.set_frame("")).ok)
	assert_true((await client.profile.set_motto("")).ok)
	assert_eq([client.profile.frame(), client.profile.motto()], ["", ""])
	assert_eq(client.amount_of("wood"), 300)


## Everything a new name takes, and the time it takes to get it.
func _start_with_the_right(player: FourXClient = client) -> void:
	await player.sign_in()
	await _get_the_items(player)
	await player.upgrade("storehouse")
	await pass_time(SECONDS_TO_BUILD)
	await _look(player)


func _get_the_items(player: FourXClient = client) -> void:
	await player.upgrade("signpost")
	assert_true((await player.quests.claim("introduce", 0)).ok)


func _look(player: FourXClient = client) -> void:
	player.profile.is_known()
	await pass_time(0)
	assert_true(player.profile.is_known())


func _look_at_home(player: FourXClient) -> void:
	player.map.is_known()
	await pass_time(0.5)


func _own_on_the_map(player: FourXClient) -> FourXMapBase:
	return player.map.bases_in(player.map.home())[0]


## The server refuses the name for the first thing that the client said was missing.
func _expect_no_name(new_name: String, reason: String) -> void:
	var missing := client.profile.missing_for_rename(new_name)
	var result := await client.profile.rename(new_name)

	assert_eq(result.reason, reason, new_name)
	assert_eq(reasons(missing).slice(0, 1), [reason], new_name)


func _unlocked() -> Array[String]:
	var ids := client.profile.avatar_ids().filter(client.profile.is_avatar_unlocked)
	return ids + client.profile.frame_ids().filter(client.profile.is_frame_unlocked)


## How far the player is with the step of a quest that counts new names.
func _names_counted() -> int:
	client.quests.is_known()
	await pass_time(0)
	for quest: FourXQuest in client.quests.all():
		if quest.id == "introduce":
			return quest.steps[1].progress

	return -1


func _is_change(request: RequestScript) -> bool:
	return request.method == RequestScript.PATCH
