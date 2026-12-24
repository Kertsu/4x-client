extends GutTest
## Who finds a place in the hospital of the fake server. The scenarios hold it to the engine, and
## here are the numbers that are hard to reach in a fight.

const Hospital := preload("res://addons/4x_client/fake/hospital.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")


func test_a_base_without_one_takes_nobody() -> void:
	var hospital := _hospital([{"hall": {}}], {"hall": [1]}, [50])
	assert_eq([hospital.capacity, hospital.wounded_percent], [0, 0.0])
	assert_eq(hospital.admit({"guard": 100}, 0), {})


func test_rooms_add_up_and_the_highest_percent_of_a_kind_counts() -> void:
	var kinds := [
		{"ward": {"capacity": 10, "woundedPercent": 30}},
		{"tent": {"capacity": 4, "woundedPercent": 20}}
	]
	var hospital := _hospital(kinds, {"ward": [1, 0, 1], "tent": [1]})
	assert_eq([hospital.capacity, hospital.wounded_percent], [24, 50.0])
	assert_eq(_hospital(kinds, {"ward": [0], "tent": [1]}).wounded_percent, 20.0)


## Whatever slot it is in, and also when a lower level has it.
func test_the_highest_percent_of_a_kind_counts_and_not_the_highest_level() -> void:
	var ward := {
		"id": "ward",
		"levels":
		[
			{"buildSeconds": 0, "hospital": {"capacity": 1, "woundedPercent": 40}},
			{"buildSeconds": 0, "hospital": {"capacity": 2, "woundedPercent": 10}},
		],
		"slots": [{}, {}],
	}
	var pack := Pack.new(PackInMemory.new({"buildings": [ward]}))
	for slots: Array in [[1, 2], [2, 1]]:
		var hospital := Hospital.of(pack, {"ward": PackedInt32Array(slots)}, [])
		assert_eq([hospital.capacity, hospital.wounded_percent], [3, 40.0])


func test_nobody_is_wounded_twice_over() -> void:
	var kinds := [
		{"ward": {"capacity": 50, "woundedPercent": 70}},
		{"tent": {"capacity": 0, "woundedPercent": 70}}
	]
	var hospital := _hospital(kinds, {"ward": [1], "tent": [1]})
	assert_eq(hospital.wounded_percent, 100.0)
	assert_eq(hospital.admit({"guard": 9}, 0), {"guard": 9})


func test_effects_change_the_sum_and_never_take_more_than_all() -> void:
	var kinds := [{"ward": {"capacity": 5, "woundedPercent": 50}}]
	assert_eq(_hospital(kinds, {"ward": [1, 1]}, [10, 5]).capacity, 11, "of 10, and not of 5 each")
	assert_eq(_hospital(kinds, {"ward": [1, 1]}, [-45]).capacity, 5)
	assert_eq(_hospital(kinds, {"ward": [1, 1]}, [-100, -30]).capacity, 0)


## With floats, these come out a hair too low.
func test_no_place_gets_lost_in_rounding() -> void:
	var cases := [[250, 29.2, 323], [375, 31.2, 492]]
	for case: Array in cases:
		var kinds := [{"ward": {"capacity": case[0], "woundedPercent": 50}}]
		assert_eq([_hospital(kinds, {"ward": [1]}, [case[1]]).capacity], [case[2]])


func test_other_effects_make_no_room() -> void:
	var pack := _pack([{"ward": {"capacity": 5, "woundedPercent": 50}}])
	var effects := FourXEffect.all_of(
		JsonRecord.of({"effects": [{"type": "load", "percent": 100}]}, "", [])
	)
	assert_eq(Hospital.of(pack, {"ward": PackedInt32Array([1])}, effects).capacity, 5)


func test_the_places_go_by_the_ids_until_none_is_left() -> void:
	var hospital := _hospital([{"ward": {"capacity": 10, "woundedPercent": 50}}], {"ward": [1]})
	var losses: Dictionary[String, int] = {"wolf": 6, "archer": 9, "guard": 8}
	assert_eq(hospital.admit(losses, 0), {"archer": 4, "guard": 4, "wolf": 2})
	assert_eq(hospital.admit(losses, 4), {"archer": 4, "guard": 2})
	assert_eq(hospital.admit(losses, 10), {})
	assert_eq(hospital.admit(losses, 25), {}, "more than there is room for")
	assert_eq(losses, {"wolf": 6, "archer": 9, "guard": 8})


func test_a_share_is_rounded_down_for_each_unit() -> void:
	var hospital := _hospital([{"ward": {"capacity": 99, "woundedPercent": 33.4}}], {"ward": [1]})
	assert_eq(hospital.admit({"archer": 2, "guard": 3, "wolf": 0}, 0), {"guard": 1})


## What the engine's `floorPercentOf` gives for these.
func test_a_percent_is_exact() -> void:
	assert_eq(Hospital.percent_of(10, 100.0), 10)
	assert_eq(Hospital.percent_of(17, 0.0), 0)
	assert_eq(Hospital.percent_of(0, 250.0), 0)
	assert_eq(Hospital.percent_of(1000, 110.1), 1101)
	assert_eq(Hospital.percent_of(9_007_199_254_740_953, 100.0), 9_007_199_254_740_953)
	assert_eq(Hospital.percent_of(6_751_027_051_675_943, 112.5), 7_594_905_433_135_435)
	assert_eq(Hospital.percent_of(200_000_000, 1.5e-7), 0)
	assert_eq(Hospital.percent_of(2_000_000_000, 1.5e-7), 3)
	assert_eq(Hospital.percent_of(1000, 1_000_100.0), 10_001_000)


## A hospital with the first level of these buildings, each `{ id: hospital }`. `levels` has the
## level of every slot.
func _hospital(kinds: Array, levels: Dictionary, percents: Array = []) -> Hospital:
	var built: Dictionary[String, PackedInt32Array] = {}
	for building_id: String in levels:
		var slots: Array = levels[building_id]
		built[building_id] = PackedInt32Array(slots)
	var entries := percents.map(
		func(percent: float) -> Dictionary: return {"type": "hospitalCapacity", "percent": percent}
	)
	var effects := FourXEffect.all_of(JsonRecord.of({"effects": entries}, "", []))
	return Hospital.of(_pack(kinds), built, effects)


func _pack(kinds: Array) -> Pack:
	var buildings := []
	for kind: Dictionary in kinds:
		for building_id: String in kind:
			var level := {"buildSeconds": 0}
			if kind[building_id]:
				level["hospital"] = kind[building_id]
			buildings.append({"id": building_id, "levels": [level], "slots": [{}, {}, {}]})
	return Pack.new(PackInMemory.new({"buildings": buildings}))
