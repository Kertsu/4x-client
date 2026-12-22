extends GutTest

const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const GOOD := {
	"resources": [{"id": "food", "defaultStorage": 100}, {"id": "gems", "premium": true}],
	"buildings":
	[{"id": "hall", "levels": [{"buildSeconds": 1, "cost": {"food": 5}}, {"buildSeconds": 2}]}],
}


func test_a_premium_resource_has_no_limit() -> void:
	var pack := Pack.new(PackInMemory.new(GOOD))

	assert_eq(pack.problems, [])
	assert_eq(pack.resources["food"].default_storage, 100.0)
	assert_eq(pack.resources["gems"].default_storage, INF)


func test_finds_levels_by_their_number() -> void:
	var hall := Pack.new(PackInMemory.new(GOOD)).buildings["hall"]

	assert_null(hall.find_level(0))
	assert_eq(hall.find_level(1).cost, {"food": 5.0})
	assert_eq(hall.find_level(2).build_seconds, 2)
	assert_null(hall.find_level(3))


func test_has_one_queue_of_each_kind_unless_it_says_otherwise() -> void:
	var pack := Pack.new(PackInMemory.new(GOOD))
	assert_eq([pack.build_queues, pack.training_queues], [1, 1])

	var kinds := GOOD.merged({"base": {"grants": {"buildQueues": 3}}})
	pack = Pack.new(PackInMemory.new(kinds))
	assert_eq([pack.build_queues, pack.training_queues], [3, 1])


func test_skips_what_it_does_not_know() -> void:
	var kinds := GOOD.duplicate(true)
	kinds["commanders"] = [{"id": "first"}]
	kinds["buildings"][0]["hologram"] = {"colour": "blue"}

	assert_eq(Pack.new(PackInMemory.new(kinds)).problems, [])


func test_says_what_is_missing() -> void:
	var problems := Pack.new(PackInMemory.new({})).problems
	assert_eq(problems, ["resources should be a list", "buildings should be a list"])


func test_says_where_a_definition_is_wrong() -> void:
	var kinds := GOOD.duplicate(true)
	kinds["buildings"][0]["levels"][1] = {"cost": {"food": "a lot"}}
	var problems := Pack.new(PackInMemory.new(kinds)).problems

	assert_eq(
		problems,
		[
			"buildings[0].levels[1].cost.food should be a number",
			"buildings[0].levels[1].buildSeconds should be a number",
		]
	)
