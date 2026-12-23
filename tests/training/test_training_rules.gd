extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const TrainingRules := preload("res://addons/4x_client/training/training_rules.gd")

const NOW_MS := BaseViews.AS_OF_MS

var pack: Pack
## A base that can train anything. A test takes away what it is about.
var view: Dictionary


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))
	view = {
		"resources":
		{
			"food": BaseViews.resource(5000, 1000, 0),
			"wood": BaseViews.resource(5000, 1000, 0),
		},
		"buildings": {"barracks": [2], "hall": [1], "storehouse": [1]},
		"items": {"permit": 100},
		"research": {"archery": 1},
	}


func test_nothing_is_missing_for_what_can_start() -> void:
	assert_eq(_reasons("guard", 1), [])
	assert_eq(_reasons("archer", 20), [])


func test_the_server_takes_only_so_many_in_one_order() -> void:
	assert_eq(_reasons("carrier", 0), ["BAD_REQUEST"])
	assert_eq(_reasons("carrier", 500), [])
	assert_eq(_reasons("carrier", 10_001)[0], "BAD_REQUEST")


func test_gives_the_price_for_all_of_them() -> void:
	var cost := TrainingRules.cost(pack, "archer", 4)
	assert_eq(cost.resources, {"food": 120, "wood": 50})
	assert_eq(cost.items, {"permit": 4})
	assert_eq(cost.seconds, 32)


func test_rounds_a_price_up_only_once() -> void:
	assert_eq(TrainingRules.cost(pack, "archer", 3).resources["wood"], 38)


func test_lists_everything_that_is_missing_at_once() -> void:
	view["resources"]["food"] = BaseViews.resource(629, 1000, 0)
	view["buildings"]["barracks"] = [1]
	view["items"] = {"permit": 20}
	view["research"] = {}
	view["trainingQueue"] = [BaseViews.training("t1", "guard", 5, 60)]
	var missing := _missing("archer", 21)

	assert_eq(
		_reasons("archer", 21),
		[
			"TRAINING_BUSY",
			"TRAINING_CAPACITY_EXCEEDED",
			"PREREQUISITE_NOT_MET",
			"PREREQUISITE_NOT_MET",
			"INSUFFICIENT_RESOURCES",
			"INSUFFICIENT_ITEMS",
		]
	)
	assert_eq([missing[0].id, missing[0].needed, missing[0].available], ["barracks", 1, 1])
	assert_eq([missing[1].id, missing[1].needed, missing[1].available], ["barracks", 21, 10])
	assert_eq([missing[4].id, missing[4].needed, missing[4].available], ["food", 630, 629])
	assert_eq([missing[5].id, missing[5].needed, missing[5].available], ["permit", 21, 20])


func test_one_of_several_levels_is_enough() -> void:
	view["buildings"]["barracks"] = [1]
	var options := _missing("archer", 1)[0].any_of
	assert_eq(options.size(), 2)
	assert_eq([options[0].id, options[0].level], ["barracks", 2])
	assert_eq([options[1].id, options[1].level], ["hall", 3])

	view["buildings"]["hall"] = [3]
	assert_eq(_reasons("archer", 1), [])


func test_research_that_has_ended_meets_a_requirement() -> void:
	view["research"] = {}
	view["researchQueue"] = [BaseViews.research("r1", "archery", 1, 60)]
	assert_eq(_reasons("archer", 1), ["PREREQUISITE_NOT_MET"])

	var base := BaseViews.state(view)
	assert_eq(TrainingRules.missing(pack, base, "archer", 1, NOW_MS + 60_000).size(), 0)


func test_needs_the_building_that_trains_it() -> void:
	view["buildings"]["barracks"] = [0]
	assert_eq(_reasons("guard", 1), ["TRAINING_BUILDING_NOT_BUILT"])
	assert_eq(_missing("guard", 1)[0].id, "barracks")


func test_every_building_trains_on_its_own() -> void:
	view["trainingQueue"] = [BaseViews.training("t1", "guard", 5, 60)]

	assert_eq(_reasons("guard", 1), ["TRAINING_BUSY"])
	assert_eq(_reasons("carrier", 1), [])


func test_a_building_without_a_limit_trains_any_number() -> void:
	assert_eq(_reasons("carrier", 400), [])


func test_all_buildings_of_a_kind_train_one_order_together() -> void:
	view["buildings"]["farm"] = [1, 1]
	view["buildings"]["watchtower"] = [0, 1]
	assert_eq(_reasons("lookout", 5), [])
	assert_eq(_reasons("lookout", 6), ["TRAINING_CAPACITY_EXCEEDED"])

	view["buildings"]["watchtower"] = [1, 2]
	assert_eq(_reasons("lookout", 17), [])
	assert_eq(_reasons("lookout", 18), ["TRAINING_CAPACITY_EXCEEDED"])
	assert_eq(_missing("lookout", 18)[0].available, 17)

	view["trainingQueue"] = [BaseViews.training("t1", "lookout", 1, 60)]
	assert_eq(_reasons("lookout", 1), ["TRAINING_BUSY"], "the queue stays one")


func test_one_building_without_a_limit_lifts_it_for_all() -> void:
	view["buildings"]["farm"] = [1, 1]
	for levels: Array in [[1, 3], [3, 1]]:
		view["buildings"]["watchtower"] = levels
		assert_eq(_reasons("lookout", 400), [])


## One that has just been built counts, and also one in a slot the pack has lost.
func test_counts_every_building_that_is_there_now() -> void:
	view["buildings"]["farm"] = [1, 1]
	view["buildings"]["watchtower"] = [1, 0, 1]
	view["buildQueue"] = [BaseViews.build("b1", "watchtower", 1, 60, 1)]
	assert_eq(_missing("lookout", 100)[0].available, 10)

	var later := TrainingRules.missing(pack, BaseViews.state(view), "lookout", 100, NOW_MS + 60_000)
	assert_eq(later[0].available, 15)


func test_a_requirement_can_ask_for_several_buildings() -> void:
	view["buildings"]["farm"] = [1, 0]
	view["buildings"]["watchtower"] = [1]
	assert_eq(_reasons("lookout", 1), ["PREREQUISITE_NOT_MET"])
	assert_eq(_missing("lookout", 1)[0].any_of[0].count, 2)

	view["buildings"]["farm"] = [1, 1]
	assert_eq(_reasons("lookout", 1), [])


func test_does_not_know_every_unit() -> void:
	assert_eq(_reasons("giant", 1), ["UNKNOWN_UNIT"])
	assert_eq(TrainingRules.cost(pack, "giant", 1).resources, {})


func _missing(unit_id: String, count: int) -> Array[FourXMissing]:
	return TrainingRules.missing(pack, BaseViews.state(view), unit_id, count, NOW_MS)


func _reasons(unit_id: String, count: int) -> Array[String]:
	var reasons: Array[String] = []
	for entry: FourXMissing in _missing(unit_id, count):
		reasons.append(entry.reason)
	return reasons
