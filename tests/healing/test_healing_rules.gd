extends GutTest

const BaseViews := preload("res://tests/support/base_views.gd")
const HealingRules := preload("res://addons/4x_client/healing/healing_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const NOW_MS := BaseViews.AS_OF_MS

var pack: Pack
## A base that can heal four knights. A test takes away what it is about.
var view: Dictionary


func before_each() -> void:
	pack = _pack({})
	view = {
		"resources":
		{
			"food": BaseViews.resource(5000, 1000, 0),
			"wood": BaseViews.resource(5000, 1000, 0),
		},
		"wounded": {"guard": 2, "knight": 4},
	}


func test_nothing_is_missing_for_what_can_start() -> void:
	assert_eq(_reasons("knight", 1), [])
	assert_eq(_reasons("knight", 4), [])


## Not even a hospital, or what training them needs: a building, items and research.
func test_asks_for_no_building() -> void:
	assert_eq(BaseViews.state(view).hospital_capacity, 0)
	assert_eq(_reasons("knight", 4), [])


func test_takes_half_of_what_training_does_when_the_pack_says_nothing() -> void:
	var cost := HealingRules.cost(pack, "knight", 3)
	assert_eq([cost.resources, cost.items], [{"food": 11, "wood": 2}, {}], "10.5 and 1.5")
	assert_eq(cost.seconds, 11, "10.5")


func test_the_pack_can_name_only_one_percent() -> void:
	pack = _pack({"heal": {"timePercent": 100}})
	var cost := HealingRules.cost(pack, "knight", 2)
	assert_eq([cost.resources["food"], cost.seconds], [7, 14])
	pack = _pack({"heal": {"costPercent": 300}})
	cost = HealingRules.cost(pack, "knight", 2)
	assert_eq([cost.resources["food"], cost.seconds], [42, 7])


func test_healing_can_be_free_and_take_no_time() -> void:
	pack = _pack({"heal": {"costPercent": 0, "timePercent": 0}})
	var cost := HealingRules.cost(pack, "knight", 4)
	assert_eq([cost.resources, cost.items, cost.seconds], [{}, {}, 0])
	view["resources"] = {}
	assert_eq(_reasons("knight", 4), [])


## The engine's `startHeal` gives these. The last ones have a tiny rest in its floats, which makes
## them one more, and the client has to say the same.
func test_rounds_like_the_engine() -> void:
	var cases := [
		[100, 55, 55],
		[50, 110, 55],
		[10_000, 33.3, 3330],
		[9999, 33.3, 3330],
		[10_000, 0.01, 1],
		[1, 0.0001, 1],
		[10_000, 0.07, 8],
		[10_000, 0.14, 15],
		[10_000, 0.17, 18],
	]
	for case: Array in cases:
		pack = _pack({"heal": {"costPercent": case[1], "timePercent": case[1]}})
		var count: int = case[0]
		var cost := HealingRules.cost(pack, "guard", count)
		assert_eq([cost.resources["food"], cost.seconds], [case[2], case[2]], str(case))


func test_lists_everything_that_is_missing_at_once() -> void:
	view["resources"]["food"] = BaseViews.resource(17, 1000, 0)
	view["healQueue"] = [BaseViews.training("h1", "guard", 1, 60)]
	var missing := _missing("knight", 5)

	assert_eq(
		_reasons("knight", 5), ["HEAL_BUSY", "INSUFFICIENT_WOUNDED", "INSUFFICIENT_RESOURCES"]
	)
	assert_eq([missing[0].needed, missing[0].available], [1, 1])
	assert_eq([missing[1].id, missing[1].needed, missing[1].available], ["knight", 5, 4])
	assert_eq([missing[2].id, missing[2].needed, missing[2].available], ["food", 18, 17])


func test_can_start_again_when_the_last_ones_are_well() -> void:
	view["healQueue"] = [BaseViews.training("h1", "guard", 1, 60)]
	var base := BaseViews.state(view)
	assert_eq(HealingRules.missing(pack, base, "knight", 1, NOW_MS + 59_999).size(), 1)
	assert_eq(HealingRules.missing(pack, base, "knight", 1, NOW_MS + 60_000), [])


func test_the_server_takes_only_so_many_in_one_order() -> void:
	view["wounded"]["guard"] = 20_000
	view["resources"]["food"] = BaseViews.resource(50_000, 1000, 0)
	assert_eq(_reasons("guard", 0), ["BAD_REQUEST"])
	assert_eq(_reasons("guard", 10_000), [])
	assert_eq(_reasons("guard", 10_001), ["BAD_REQUEST"])
	var too_many := _missing("guard", 10_001)[0]
	assert_eq([too_many.id, too_many.needed, too_many.available], ["guard", 10_001, 10_000])


func test_does_not_know_every_unit() -> void:
	assert_eq(_reasons("giant", 0), ["BAD_REQUEST", "UNKNOWN_UNIT"])
	var cost := HealingRules.cost(pack, "giant", 1)
	assert_eq([cost.resources, cost.seconds], [{}, 0])


func _pack(settings: Dictionary) -> Pack:
	var units := [
		{"id": "guard", "trainCost": {"food": 1}, "trainSeconds": 1, "trainedIn": "barracks"},
		{
			"id": "knight",
			"trainCost": {"food": 7, "wood": 1},
			"itemCost": {"permit": 1},
			"trainSeconds": 7,
			"trainedIn": "barracks",
			"requires": [{"researchId": "riding", "level": 1}],
		},
	]
	var kinds := {"resources": [], "buildings": [], "units": units, "base": settings}
	return Pack.new(PackInMemory.new(kinds))


func _missing(unit_id: String, count: int) -> Array[FourXMissing]:
	return HealingRules.missing(pack, BaseViews.state(view), unit_id, count, NOW_MS)


func _reasons(unit_id: String, count: int) -> Array[String]:
	var reasons: Array[String] = []
	for entry: FourXMissing in _missing(unit_id, count):
		reasons.append(entry.reason)
	return reasons
