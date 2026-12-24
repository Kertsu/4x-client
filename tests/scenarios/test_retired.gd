extends "scenario_test.gd"
## What the pack takes out, and what starts later. The server gets a newer version of the pack in
## which half of everything is retired, and the client reads it when it signs in again.

const Folders := preload("../support/folders.gd")

const NEWER_PACK := "res://tests/content_retired"
const KEPT := "user://test_retired_scenarios"

const SECONDS_TO_FESTIVAL := 60
const SECONDS_TO_PARTY := 120

## Whether the client keeps the pack that the game came with.
var is_client_old := false


func before_each() -> void:
	Folders.remove(KEPT)
	await super()
	await client.sign_in()


func after_each() -> void:
	await super()
	Folders.remove(KEPT)


func pack_folder() -> String:
	return "res://tests/content_retiring"


func pack_of_the_game() -> FourXPackFolder:
	if is_client_old:
		return FourXPackFolder.new(pack_folder())
	return FourXServerPack.new(pack_folder(), KEPT)


func test_nobody_gets_what_was_taken_out() -> void:
	assert_eq(_everything(), _all_ids())
	await _take_out()

	assert_eq(_everything(), _live_ids())
	await _expect_refusal("upgrade", ["shrine"], "RETIRED")
	await _expect_refusal("train", ["knight", 1], "RETIRED")
	await _expect_refusal("research", ["lore"], "RETIRED")
	await _expect_refusal("choose_role", ["hermit"], "RETIRED")
	assert_eq((await client.store.buy("relic-deal")).reason, "OFFER_UNAVAILABLE")
	assert_eq(_ids(client.store.offers()), ["crate-deal"])
	assert_true((await client.choose_role("mason")).ok)
	assert_eq(_reasons_of(client.missing_for_role("hermit")), ["RETIRED", "ROLE_ALREADY_CHOSEN"])
	await _expect_refusal("choose_role", ["hermit"], "RETIRED")


## Before everything else but what doesn't exist.
func test_it_is_refused_before_anything_else() -> void:
	assert_true((await client.upgrade("shrine")).ok)
	assert_true((await client.train("knight", 1)).ok)
	assert_true((await client.research("lore")).ok)
	assert_true((await client.upgrade("hall")).ok)
	await _take_out()

	await _expect_refusal("upgrade", ["shrine"], "RETIRED")
	await _expect_refusal("upgrade", ["shrine", 2], "RETIRED")
	await _expect_refusal("upgrade", ["tower"], "QUEUE_BUSY")
	await _expect_refusal("train", ["knight", 100], "RETIRED")
	await _expect_refusal("train", ["knight", 0], "BAD_REQUEST")
	await _expect_refusal("train", ["guard", 1], "TRAINING_BUSY")
	await _expect_refusal("research", ["lore"], "RETIRED")
	await _expect_refusal("research", ["tactics"], "RESEARCH_BUSY")


func test_what_runs_ends_as_always_and_stays() -> void:
	assert_true((await client.upgrade("shrine", 1)).ok)
	assert_true((await client.train("knight", 2)).ok)
	assert_true((await client.research("lore")).ok)
	assert_true((await client.choose_role("hermit")).ok)
	await _take_out()
	var held := _live_ids()
	held.buildings = ["hall", "camp", "shrine", "tower"]
	held.units = ["guard", "knight"]
	held.research = ["tactics", "lore"]
	held.roles = ["mason", "hermit"]
	assert_eq(_everything(), held)

	# The shrine is still on its way there, so the tower waits for either.
	assert_eq(_options(client.missing_for_upgrade("tower")), [["shrine", "hall"]])
	await pass_time(15)
	assert_eq(finished(), ["2 knight", "shrine #1 1", "lore 1"])
	assert_eq(_everything(), held)
	assert_eq([client.level_of("shrine", 1), client.units_of("knight")], [1, 2])
	assert_eq(client.research_level_of("lore"), 1)
	await _expect_refusal("upgrade", ["shrine", 1], "RETIRED")
	await _expect_refusal("upgrade", ["shrine", 0], "RETIRED")

	# It still counts for what is there.
	assert_true((await client.upgrade("tower")).ok)
	await pass_time(5)
	assert_eq(_options(client.missing_for_upgrade("tower")), [["hall"]])


func test_units_still_march() -> void:
	assert_true((await client.train("knight", 2)).ok)
	await pass_time(5)
	await _take_out()
	assert_true((await client.formations.set_army(0, {"knight": 2})).ok)
	assert_true((await client.marches.send_to_spawn("den", {"knight": 2})).ok)
	assert_eq([client.units_of("knight"), client.unit_ids()], [0, ["guard", "knight"]])
	await pass_time(20)

	assert_eq(news.count("den home"), 1)
	assert_eq([client.units_of("knight"), client.unit_ids()], [2, ["guard", "knight"]])


func test_items_can_be_used_until_they_are_gone() -> void:
	assert_true((await client.daily_reward.claim()).ok)
	await _take_out()
	assert_eq(client.item_ids(), ["crate", "old-crate", "charm"])
	assert_eq(client.resource_ids(), ["food"])
	assert_true((await client.use_item("old-crate")).ok)
	assert_eq([client.item_ids(), client.amount_of("relics")], [["crate", "charm"], 5])
	assert_eq(client.resource_ids(), ["food", "relics"])

	assert_true((await client.use_item("charm")).ok)
	assert_eq([client.items_of("charm"), client.item_ids()], [0, ["crate", "charm"]])
	news.clear()
	await pass_time(30)
	assert_eq(client.item_ids(), ["crate"])
	assert_eq(news.slice(0, 2), ["changed", "charm is over"])


## The first step was reached before, and the others go by the levels of now.
func test_a_quest_stays_while_it_has_something_to_claim() -> void:
	assert_true((await client.train("guard", 2)).ok)
	await pass_time(3)
	await _take_out()
	await _look_at_quests()
	assert_eq(_quest_ids(), ["old-deeds", "after-party"])
	assert_true((await client.quests.claim("old-deeds", 0)).ok)
	assert_eq(_quest_ids(), ["after-party"])
	assert_eq(client.amount_of("relics"), 5)
	assert_eq((await client.quests.claim("old-deeds", 1)).reason, "STEP_NOT_REACHED")

	assert_true((await client.upgrade("hall")).ok)
	await pass_time(20)
	await _look_at_quests()
	assert_eq(_quest_ids(), ["old-deeds", "after-party"])
	assert_true((await client.quests.claim("old-deeds", 2)).ok)
	assert_eq((await client.quests.claim("old-deeds", 2)).reason, "ALREADY_CLAIMED")
	assert_eq(_quest_ids(), ["after-party"])


## What happened before counts, also when the server only finds out afterwards.
func test_a_quest_counts_what_happened_before() -> void:
	assert_true((await client.train("guard", 1)).ok)
	assert_true((await client.upgrade("shrine")).ok)
	lines[0].is_cut = true
	await pass_time(11)
	await _update_pack()
	lines[0].is_cut = false
	await _come_back()
	await _look_at_quests()
	assert_eq(_quest_ids(), ["old-deeds", "old-chores", "after-party"])

	assert_true((await client.train("guard", 1)).ok)
	await pass_time(1)
	await _look_at_quests()
	assert_eq(client.quests.all()[0].steps[0].progress, 1)
	assert_eq((await client.quests.claim("old-deeds", 0)).reason, "STEP_NOT_REACHED")
	# A level doesn't count any more for one that starts over.
	assert_eq((await client.quests.claim("old-chores", 1)).reason, "STEP_NOT_REACHED")
	await sleep_days(1)
	await _look_at_quests()
	assert_eq(_quest_ids(), ["old-deeds", "festival", "after-party"])
	client.reports.all()
	await pass_time(0)
	assert_eq(client.reports.all()[0].kind, "quest.rewarded")


func test_a_quest_shows_when_it_starts() -> void:
	await _look_at_quests()
	assert_eq(_quest_ids(), ["old-deeds", "old-chores", "after-party"])
	assert_eq(_quest("after-party").waits_for, "festival")
	assert_eq((await client.quests.claim("festival", 0)).reason, "QUEST_UNAVAILABLE")
	assert_eq((await client.quests.claim("festival", 7)).reason, "QUEST_UNAVAILABLE")
	# It ends before the festival.
	assert_true((await client.upgrade("shrine")).ok)
	await pass_time(SECONDS_TO_FESTIVAL - 1)
	await _look_at_quests()
	assert_false("festival" in _quest_ids())

	await pass_time(1)
	await _look_at_quests()
	assert_eq(_quest_ids(), ["old-deeds", "festival", "old-chores", "after-party"])
	assert_eq(_quest("festival").steps[0].progress, 0)
	assert_true((await client.upgrade("shrine")).ok)
	await pass_time(10)
	assert_true((await client.quests.claim("festival", 0)).ok)
	assert_eq(_quest("after-party").waits_for, "")
	assert_true((await client.quests.claim("after-party", 0)).ok)


## The day on which it would have started comes, and nothing does.
func test_a_quest_that_was_taken_out_before_it_started() -> void:
	await _take_out()
	assert_eq((await client.quests.claim("old-party", 0)).reason, "QUEST_UNAVAILABLE")
	await pass_time(SECONDS_TO_PARTY)
	await _look_at_quests()
	assert_eq(_quest_ids(), ["festival", "after-party"])
	assert_eq((await client.quests.claim("old-party", 0)).reason, "STEP_NOT_REACHED")


## The player is in, and hears of it with the next request.
func test_it_goes_while_somebody_plays() -> void:
	assert_true((await client.train("knight", 1)).ok)
	await _look_at_quests()
	assert_eq(_quest_ids(), ["old-deeds", "old-chores", "after-party"])
	await _update_pack()
	assert_eq(_everything(), _all_ids())
	await pass_time(3)

	var held := _live_ids()
	held.units = ["guard", "knight"]
	assert_eq(_everything(), held)
	await _expect_refusal("upgrade", ["shrine"], "RETIRED")
	await _expect_refusal("train", ["knight", 1], "RETIRED")
	await _look_at_quests()
	assert_eq(_quest_ids(), ["after-party"])
	await pass_time(SECONDS_TO_FESTIVAL)
	await _look_at_quests()
	assert_eq(_quest_ids(), ["festival", "after-party"])


## The game's pack knows nothing of it yet.
func test_the_server_says_it_to_an_older_client() -> void:
	is_client_old = true
	await _take_out()
	is_client_old = false
	assert_eq(client.missing_for_upgrade("shrine"), [])
	for order: Callable in [
		client.upgrade.bind("shrine"),
		client.train.bind("knight", 1),
		client.research.bind("lore"),
		client.choose_role.bind("hermit"),
	]:
		var result: FourXResult = await order.call()
		assert_eq(result.reason, "RETIRED")
		await until_answered()


## An operator takes it out, and the player comes back.
func _take_out() -> void:
	await _update_pack()
	await _come_back()


func _update_pack() -> void:
	await until_answered()
	await update_pack(NEWER_PACK)


func _come_back() -> void:
	restart()
	assert_true((await client.sign_in()).ok)
	await until_answered()


func _look_at_quests() -> void:
	client.quests.all()
	await pass_time(0)


func _quest_ids() -> Array:
	return _ids(client.quests.all())


func _quest(id: String) -> FourXQuest:
	return client.quests.all()[_quest_ids().find(id)]


func _ids(entries: Array) -> Array:
	return entries.map(func(entry: Object) -> String: return entry.get("id"))


func _reasons_of(missing: Array[FourXMissing]) -> Array[String]:
	return reasons(missing)


## The buildings and the research that each missing entry names.
func _options(missing: Array[FourXMissing]) -> Array:
	return missing.map(func(entry: FourXMissing) -> Array: return _ids(entry.any_of))


func _everything() -> Dictionary:
	return {
		"resources": client.resource_ids(),
		"buildings": client.building_ids(),
		"units": client.unit_ids(),
		"research": client.research_ids(),
		"items": client.item_ids(),
		"roles": client.role_ids(),
	}


func _all_ids() -> Dictionary:
	return {
		"resources": ["food", "relics"],
		"buildings": ["hall", "camp", "shrine", "tower"],
		"units": ["guard", "knight"],
		"research": ["tactics", "lore"],
		"items": ["crate", "old-crate", "charm"],
		"roles": ["mason", "hermit"],
	}


func _live_ids() -> Dictionary:
	return {
		"resources": ["food"],
		"buildings": ["hall", "camp", "tower"],
		"units": ["guard"],
		"research": ["tactics"],
		"items": ["crate"],
		"roles": ["mason"],
	}
