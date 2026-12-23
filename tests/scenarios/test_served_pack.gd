extends "scenario_test.gd"
## A game that came with an older pack than the server plays by, and a server that gets a newer one.

const Folders := preload("../support/folders.gd")
const Meddler := preload("../support/meddler.gd")

const NEWER_PACK := "res://tests/content_served_next"
const KEPT := "user://test_server_pack_scenarios"

## Stands before the transcript, so that a scenario can do something between two requests.
var meddler: Meddler


func before_each() -> void:
	Folders.remove(KEPT)
	await super()


func after_each() -> void:
	await super()
	Folders.remove(KEPT)


func start_server() -> FourXConnection:
	meddler = Meddler.new(super())
	return meddler


func pack_folder() -> String:
	return "res://tests/content_served"


func pack_of_the_game() -> FourXPackFolder:
	return FourXServerPack.new("res://tests/content_for_three", KEPT)


func test_reads_the_pack_of_the_server_once() -> void:
	assert_eq(client.building_ids(), [])
	assert_true((await client.sign_in()).ok)
	assert_eq(client.building_ids(), ["hall", "farm"])
	assert_eq(client.cost_of_upgrade("hall").resources, {"food": 30})
	assert_true((await client.upgrade("hall")).ok)
	assert_eq(client.amount_of("food"), 70)
	await until_answered()

	restart()
	assert_eq(client.building_ids(), ["hall", "farm"])
	assert_true((await client.sign_in()).ok)
	assert_eq(client.builds().size(), 1)


func test_plays_on_after_the_server_got_a_newer_pack() -> void:
	await client.sign_in()
	assert_true((await client.upgrade("farm")).ok)
	await update_pack(NEWER_PACK)
	await pass_time(20)

	restart()
	assert_true((await client.sign_in()).ok)
	assert_eq(client.cost_of_upgrade("hall").resources, {"food": 12})
	# What is new isn't in the base, also when a new base starts with it.
	assert_eq(client.amount_of("ore"), 0)
	assert_eq(client.level_of("mine"), 0)
	assert_eq(client.level_of("farm"), 1)
	assert_true((await client.upgrade("mine")).ok)
	await pass_time(15)
	# The engine makes nothing of a resource that a base has never had.
	assert_eq(client.level_of("mine"), 1)
	assert_eq(client.amount_of("ore"), 0)
	assert_true((await client.upgrade("hall")).ok)


## The manifest is from the server before, and it is the new one that gets asked for the files.
func test_the_server_is_replaced_during_the_download() -> void:
	var is_replaced := [false]
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if request.path == Transcript.MANIFEST_PATH and not is_replaced[0]:
			is_replaced[0] = true
			await update_pack(NEWER_PACK)
		return answer
	start(client.sign_in)
	await _until_signed_in()

	assert_true(results[0].ok)
	assert_eq(client.building_ids(), ["hall", "farm", "mine"])
	assert_eq(client.level_of("mine"), 0)


## The client waits a second before it asks again.
func _until_signed_in() -> void:
	for tries: int in 5:
		await until_answered()
		if results.is_empty():
			await pass_time(1)
