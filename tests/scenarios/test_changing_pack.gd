extends "scenario_test.gd"
## The server gets a newer pack while the player is in.

const Folders := preload("../support/folders.gd")

const NEWER_PACK := "res://tests/content_served_next"
const KEPT := "user://test_changing_pack_scenarios"

## What the client told and what the hall cost by then.
var changes: Array[Dictionary]


func before_each() -> void:
	Folders.remove(KEPT)
	changes = []
	await super()
	client.pack_changed.connect(
		func() -> void: changes.append(client.cost_of_upgrade("hall").resources)
	)
	await client.sign_in()


func after_each() -> void:
	await super()
	Folders.remove(KEPT)


func pack_folder() -> String:
	return "res://tests/content_served"


func pack_of_the_game() -> FourXPackFolder:
	return FourXServerPack.new(pack_folder(), KEPT)


func test_a_read_names_the_new_pack() -> void:
	assert_true((await client.upgrade("farm")).ok)
	assert_eq(client.cost_of_upgrade("hall").resources, {"food": 30})
	await update_pack(NEWER_PACK)
	# The base is read when the farm is ready.
	await pass_time(10)

	assert_eq(changes, [{"food": 12}])
	assert_eq(news.count("farm 1"), 1)
	assert_eq(client.building_ids(), ["hall", "farm", "mine"])
	assert_eq(client.missing_for_upgrade("hall"), [])
	assert_true((await client.upgrade("hall")).ok)
	await pass_time(20)
	assert_eq(client.level_of("hall"), 2)
	assert_eq(changes.size(), 1)


func test_an_order_names_the_new_pack() -> void:
	await update_pack(NEWER_PACK)
	assert_true((await client.upgrade("mine")).ok, "the server knows it already")
	await pass_time(1)

	assert_eq(changes, [{"food": 12}])
	assert_eq(client.builds()[0].building_id, "mine")
	await pass_time(10)
	assert_eq(news.count("mine 1"), 1)


## A refusal names it like any other answer.
func test_a_refusal_names_the_new_pack() -> void:
	await update_pack(NEWER_PACK)
	assert_eq((await client.upgrade("castle")).reason, "UNKNOWN_BUILDING")
	await pass_time(1)
	assert_eq(changes, [{"food": 12}])
	assert_eq(client.amount_of("food"), 100)
