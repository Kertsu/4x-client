extends "support/client_test.gd"
## The server takes half of everything out while a player is in.

const ChangedPack := preload("support/changed_pack.gd")
const Folders := preload("support/folders.gd")

const NEWER_PACK := "res://tests/content_retired"
const KEPT := "user://test_retired_while_playing"

## What there was at each `pack_changed`.
var seen: Array[Dictionary]


func before_each() -> void:
	Folders.remove(KEPT)
	seen = []
	super()
	client.pack_changed.connect(func() -> void: seen.append(_everything()))
	await client.sign_in()
	news.clear()


func after_each() -> void:
	Folders.remove(KEPT)


func pack_folder() -> String:
	return "res://tests/content_retiring"


func pack_of_the_game() -> FourXPackFolder:
	return FourXServerPack.new(pack_folder(), KEPT)


func test_the_lists_are_right_at_the_signal() -> void:
	server.set_units("knight", 1)
	server.set_items("charm", 1)
	server.set_research("lore", 1)
	server.set_amount("relics", 2)
	_take_out()

	assert_eq(
		seen,
		[
			{
				"resources": ["food", "relics"],
				"buildings": ["hall", "camp", "tower"],
				"units": ["guard", "knight"],
				"research": ["tactics", "lore"],
				"items": ["crate", "charm"],
				"roles": ["mason"],
			}
		]
	)
	assert_eq(reasons(client.missing_for_upgrade("shrine")), ["RETIRED"])
	assert_eq(reasons(client.missing_for_training("knight", 1)), ["RETIRED"])
	assert_eq(reasons(client.missing_for_research("lore")), ["RETIRED"])
	assert_eq(reasons(client.missing_for_role("hermit")), ["RETIRED"])


func test_a_job_that_runs_goes_on() -> void:
	assert_true((await client.upgrade("shrine")).ok)
	var build := client.builds()[0]
	_take_out()
	assert_true("shrine" in client.building_ids())
	clock.advance(client.time_left(build))
	assert_eq(finished(), ["shrine 1"])
	assert_true("shrine" in client.building_ids())


func test_an_order_under_way_is_refused() -> void:
	server.update_pack(FourXPackFolder.new(NEWER_PACK))
	assert_eq((await client.upgrade("shrine")).reason, "RETIRED")
	clock.advance(1)
	assert_eq(seen.size(), 1)
	assert_false("shrine" in client.building_ids())


func test_the_quests_follow() -> void:
	server.set_quest_points("old-deeds", 0, 2)
	_look()
	assert_eq(_quest_ids(), ["old-deeds", "old-chores", "after-party"])
	_take_out()
	_look()
	assert_eq(_quest_ids(), ["old-deeds", "after-party"])
	assert_true((await client.quests.claim("old-deeds", 0)).ok)
	assert_eq(_quest_ids(), ["after-party"])


## Only the new pack has the moment, and the client has never asked for it before.
func test_a_quest_that_only_the_new_pack_has() -> void:
	var content: Dictionary = ChangedPack.new(NEWER_PACK).content_of("quests.json")
	var quests: Array = content.quests
	var soon := {
		"id": "surprise", "reset": "none", "availableFrom": "2026-01-01T00:00:30Z", "steps": []
	}
	quests.append(soon)
	_look()
	server.update_pack(ChangedPack.new(NEWER_PACK, {"quests.json": content}))
	_wake()
	_look()
	assert_eq(_quest_ids(), ["after-party"])
	clock.advance(30)
	_look()
	assert_eq(_quest_ids(), ["after-party", "surprise"])


func _take_out() -> void:
	server.update_pack(FourXPackFolder.new(NEWER_PACK))
	_wake()
	assert_eq(seen.size(), 1)


func _wake() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(0)


func _look() -> void:
	client.quests.all()
	clock.advance(0)


func _quest_ids() -> Array:
	return client.quests.all().map(func(quest: FourXQuest) -> String: return quest.id)


func _everything() -> Dictionary:
	return {
		"resources": client.resource_ids(),
		"buildings": client.building_ids(),
		"units": client.unit_ids(),
		"research": client.research_ids(),
		"items": client.item_ids(),
		"roles": client.role_ids(),
	}
