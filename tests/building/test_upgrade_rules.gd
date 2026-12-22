extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const UpgradeRules := preload("res://addons/4x_client/building/upgrade_rules.gd")

const NOW_MS := BaseViews.AS_OF_MS

var pack: Pack
## A base that can pay for anything. A test takes away what it is about.
var view: Dictionary


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))
	view = {
		"resources":
		{
			"food": BaseViews.resource(5000, 1000, 0),
			"wood": BaseViews.resource(5000, 1000, 0),
			"gems": BaseViews.resource(5000, null, 0),
		},
		"buildings": {"hall": [1], "farm": [1], "storehouse": [2]},
		"items": {"permit": 5},
		"research": {"archery": 1},
		"queueLimits": {"build": 2, "training": 1},
	}


func test_nothing_is_missing_for_what_can_start() -> void:
	assert_eq(_reasons("hall"), [])
	assert_eq(_reasons("barracks"), [])


func test_gives_the_price_of_the_next_level() -> void:
	view["buildings"]["hall"] = [2]
	var cost := UpgradeRules.cost(pack, BaseViews.state(view), "hall", 0, NOW_MS)

	assert_eq(cost.resources, {"food": 2000, "wood": 2000, "gems": 10})
	assert_eq(cost.items, {"permit": 2})
	assert_eq(cost.seconds, 3600)


func test_there_is_no_price_after_the_last_level() -> void:
	view["buildings"]["hall"] = [3]
	var cost := UpgradeRules.cost(pack, BaseViews.state(view), "hall", 0, NOW_MS)

	assert_eq(cost.resources, {})
	assert_eq(cost.seconds, 0)


func test_lists_everything_that_is_missing_at_once() -> void:
	view["resources"]["food"] = BaseViews.resource(1999, 1000, 0)
	view["resources"]["gems"] = BaseViews.resource(0, null, 0)
	view["buildings"] = {"hall": [2], "storehouse": [1]}
	view["items"] = {}
	view["research"] = {}
	view["buildQueue"] = [
		BaseViews.build("b1", "farm", 2, 60), BaseViews.build("b2", "barracks", 1, 60)
	]
	var missing := _missing("hall")

	assert_eq(
		_reasons("hall"),
		[
			"QUEUE_BUSY",
			"PREREQUISITE_NOT_MET",
			"PREREQUISITE_NOT_MET",
			"INSUFFICIENT_RESOURCES",
			"INSUFFICIENT_RESOURCES",
			"INSUFFICIENT_ITEMS",
		]
	)
	assert_eq([missing[0].needed, missing[0].available], [2, 2])
	assert_eq(_option(missing[1]), ["building", "storehouse", 2])
	assert_eq(_option(missing[2]), ["research", "archery", 1])
	assert_eq([missing[3].id, missing[3].needed, missing[3].available], ["food", 2000, 1999])
	assert_eq([missing[4].id, missing[4].needed, missing[4].available], ["gems", 10, 0])
	assert_eq([missing[5].id, missing[5].needed, missing[5].available], ["permit", 2, 0])


func test_a_building_can_be_upgraded_once_at_a_time() -> void:
	view["buildQueue"] = [BaseViews.build("b1", "hall", 2, 60)]
	assert_eq(_reasons("hall"), ["ALREADY_QUEUED"])
	assert_eq(_missing("hall")[0].id, "hall")
	assert_eq(_reasons("barracks"), [])


func test_a_build_that_has_ended_is_out_of_the_way() -> void:
	view["buildQueue"] = [BaseViews.build("b1", "hall", 2, 60)]
	view["queueLimits"]["build"] = 1
	assert_eq(_reasons("barracks"), ["QUEUE_BUSY"])

	var base := BaseViews.state(view)
	assert_eq(UpgradeRules.missing(pack, base, "barracks", 0, NOW_MS + 60_000).size(), 0)


func test_research_that_has_ended_meets_a_requirement() -> void:
	view["buildings"]["hall"] = [2]
	view["research"] = {}
	view["researchQueue"] = [BaseViews.research("r1", "archery", 1, 60)]
	assert_eq(_reasons("hall"), ["PREREQUISITE_NOT_MET"])

	var base := BaseViews.state(view)
	assert_eq(UpgradeRules.missing(pack, base, "hall", 0, NOW_MS + 59_999).size(), 1)
	assert_eq(UpgradeRules.missing(pack, base, "hall", 0, NOW_MS + 60_000).size(), 0)


func test_nothing_comes_after_the_last_level() -> void:
	view["buildings"]["hall"] = [3]
	assert_eq(_reasons("hall"), ["MAX_LEVEL_REACHED"])


func test_does_not_know_every_building() -> void:
	assert_eq(_reasons("moat"), ["UNKNOWN_BUILDING"])
	assert_eq(UpgradeRules.cost(pack, BaseViews.state(view), "moat", 0, NOW_MS).resources, {})


func test_every_slot_goes_its_own_way() -> void:
	view["buildings"]["farm"] = [2, 1]
	view["queueLimits"]["build"] = 3
	view["buildQueue"] = [BaseViews.build("b1", "farm", 2, 60, 1)]
	var base := BaseViews.state(view)

	assert_eq(_reasons("farm", 1), ["ALREADY_QUEUED"])
	assert_eq(_missing("farm", 1)[0].id, "farm")
	assert_eq(UpgradeRules.cost(pack, base, "farm", 0, NOW_MS).seconds, 40)
	assert_eq(UpgradeRules.cost(pack, base, "farm", 1, NOW_MS).seconds, 30)
	assert_eq(UpgradeRules.cost(pack, base, "farm", 2, NOW_MS).seconds, 10)
	view["buildings"]["farm"] = [2, 3]
	view["buildQueue"] = []
	assert_eq(_reasons("farm", 1), ["MAX_LEVEL_REACHED"])


## As one list, the slot's own first, like the engine.
func test_an_empty_slot_needs_what_it_and_the_first_level_require() -> void:
	view["buildings"]["farm"] = [0]
	assert_eq(_reasons("watchtower", 1), ["PREREQUISITE_NOT_MET", "PREREQUISITE_NOT_MET"])
	var missing := _missing("watchtower", 1)
	assert_eq(_option(missing[0]), ["building", "farm", 1])
	assert_eq(_option(missing[1]), ["building", "signpost", 1])

	assert_eq(_missing("watchtower", 0).size(), 1)
	view["buildings"]["signpost"] = [1]
	assert_eq(_missing("watchtower", 0).size(), 0)
	assert_eq(_missing("watchtower", 1).size(), 1)


func test_what_a_slot_requires_counts_only_for_building_it() -> void:
	view["buildings"]["farm"] = [1, 1, 0]
	assert_eq(_reasons("farm", 2), ["PREREQUISITE_NOT_MET"])

	view["buildings"]["farm"] = [1, 1, 1]
	assert_eq(_reasons("farm", 2), [])


## In whatever slots they are, and the one that is upgraded counts with the level it has.
func test_a_requirement_can_ask_for_several_buildings() -> void:
	view["buildings"]["farm"] = [2, 1, 1]
	var missing := _missing("farm", 0)
	assert_eq(_reasons("farm", 0), ["PREREQUISITE_NOT_MET"])
	assert_eq(_option(missing[0]), ["building", "farm", 2])
	assert_eq(missing[0].any_of[0].count, 2)

	view["buildings"]["farm"] = [2, 1, 3]
	assert_eq(_reasons("farm", 0), [])
	view["buildings"]["farm"] = [1, 2, 0]
	view["buildQueue"] = [BaseViews.build("b1", "farm", 2, 60, 0)]
	assert_eq(_reasons("farm", 1), ["PREREQUISITE_NOT_MET"])
	assert_eq(UpgradeRules.missing(pack, BaseViews.state(view), "farm", 1, NOW_MS + 60_000), [])


func test_buildings_in_slots_the_pack_lost_count_but_stay_as_they_are() -> void:
	view["buildings"]["farm"] = [2, 0, 0, 2]
	assert_eq(_reasons("farm", 0), [])
	assert_eq(_reasons("farm", 3), ["UNKNOWN_SLOT"])
	assert_eq(UpgradeRules.cost(pack, BaseViews.state(view), "farm", 3, NOW_MS).seconds, 0)


## Nothing else is worth saying then.
func test_does_not_know_every_slot() -> void:
	view["queueLimits"]["build"] = 0
	var missing := _missing("farm", 3)
	assert_eq(_reasons("farm", 3), ["UNKNOWN_SLOT"])
	assert_eq([missing[0].id, missing[0].needed, missing[0].available], ["farm", 3, 3])
	assert_eq(_reasons("hall", 1), ["UNKNOWN_SLOT"])
	assert_eq(_reasons("moat", 1), ["UNKNOWN_BUILDING"])

	assert_eq(_reasons("farm", -1), ["BAD_REQUEST"])
	assert_eq([_missing("farm", -1)[0].id, _missing("farm", -1)[0].needed], ["farm", -1])
	assert_eq(_reasons("moat", -1), ["BAD_REQUEST"])
	assert_eq(UpgradeRules.cost(pack, BaseViews.state(view), "farm", -1, NOW_MS).seconds, 0)


func test_counts_what_has_come_in_since() -> void:
	view["resources"]["wood"] = BaseViews.resource(45, 1000, 3600)
	var base := BaseViews.state(view)

	assert_eq(UpgradeRules.missing(pack, base, "hall", 0, NOW_MS + 4999).size(), 1)
	assert_eq(UpgradeRules.missing(pack, base, "hall", 0, NOW_MS + 5000).size(), 0)


func _missing(building_id: String, slot: int = 0) -> Array[FourXMissing]:
	return UpgradeRules.missing(pack, BaseViews.state(view), building_id, slot, NOW_MS)


func _reasons(building_id: String, slot: int = 0) -> Array[String]:
	var reasons: Array[String] = []
	for entry: FourXMissing in _missing(building_id, slot):
		reasons.append(entry.reason)
	return reasons


func _option(entry: FourXMissing) -> Array:
	assert_eq(entry.any_of.size(), 1)
	return [entry.any_of[0].kind, entry.any_of[0].id, entry.any_of[0].level]
