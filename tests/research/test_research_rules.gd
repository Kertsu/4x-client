extends GutTest

const BaseViews := preload("res://tests/support/base_views.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const ResearchRules := preload("res://addons/4x_client/research/research_rules.gd")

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
		},
		"buildings": {"barracks": [1], "storehouse": [1]},
		"items": {"permit": 5},
		"research": {"archery": 1},
		"queueLimits": {"build": 1, "training": 1, "research": 2},
	}


func test_nothing_is_missing_for_what_can_start() -> void:
	assert_eq(_reasons("archery"), [])
	assert_eq(_reasons("logistics"), [])


func test_gives_the_price_of_the_next_level() -> void:
	var cost := ResearchRules.cost(pack, BaseViews.state(view), "archery", NOW_MS)

	assert_eq(cost.resources, {"food": 60, "wood": 13})
	assert_eq(cost.items, {"permit": 1})
	assert_eq(cost.seconds, 90)


func test_there_is_no_price_after_the_last_level() -> void:
	view["research"] = {"archery": 2}
	var cost := ResearchRules.cost(pack, BaseViews.state(view), "archery", NOW_MS)

	assert_eq(cost.resources, {})
	assert_eq(cost.items, {})
	assert_eq(cost.seconds, 0)


func test_lists_everything_that_is_missing_at_once() -> void:
	view["resources"]["food"] = BaseViews.resource(59, 1000, 0)
	view["resources"]["wood"] = BaseViews.resource(12, 1000, 0)
	view["buildings"] = {}
	view["items"] = {}
	view["researchQueue"] = [
		BaseViews.research("r1", "archery", 2, 60), BaseViews.research("r2", "logistics", 1, 60)
	]
	var missing := _missing("archery")

	assert_eq(
		_reasons("archery"),
		[
			"RESEARCH_BUSY",
			"ALREADY_QUEUED",
			"PREREQUISITE_NOT_MET",
			"INSUFFICIENT_RESOURCES",
			"INSUFFICIENT_RESOURCES",
			"INSUFFICIENT_ITEMS",
		]
	)
	assert_eq([missing[0].id, missing[0].needed, missing[0].available], ["", 2, 2])
	assert_eq(missing[1].id, "archery")
	assert_eq([missing[2].any_of[0].kind, missing[2].any_of[0].id], ["building", "barracks"])
	assert_eq([missing[3].id, missing[3].needed, missing[3].available], ["food", 60, 59])
	assert_eq([missing[4].id, missing[4].needed, missing[4].available], ["wood", 13, 12])
	assert_eq([missing[5].id, missing[5].needed, missing[5].available], ["permit", 1, 0])


func test_a_research_can_run_once_at_a_time() -> void:
	view["researchQueue"] = [BaseViews.research("r1", "archery", 2, 60)]
	assert_eq(_reasons("archery"), ["ALREADY_QUEUED"])
	assert_eq(_reasons("logistics"), [])


func test_builds_and_training_leave_the_queue_free() -> void:
	view["buildQueue"] = [BaseViews.build("b1", "hall", 2, 60)]
	view["trainingQueue"] = [BaseViews.training("t1", "guard", 5, 60)]
	view["queueLimits"]["research"] = 1

	assert_eq(_reasons("logistics"), [])


## For its own next level, for its queue and for what requires it.
func test_research_that_has_ended_counts_at_once() -> void:
	view["research"] = {"logistics": 1}
	view["researchQueue"] = [BaseViews.research("r1", "archery", 1, 60)]
	view["queueLimits"]["research"] = 1
	assert_eq(_reasons("archery"), ["RESEARCH_BUSY", "ALREADY_QUEUED"])
	assert_eq(_reasons("fletching"), ["RESEARCH_BUSY", "PREREQUISITE_NOT_MET"])

	var base := BaseViews.state(view)
	var end_ms := NOW_MS + 60_000
	assert_eq(ResearchRules.missing(pack, base, "archery", end_ms), [])
	assert_eq(ResearchRules.cost(pack, base, "archery", end_ms).seconds, 90)
	assert_eq(ResearchRules.missing(pack, base, "fletching", end_ms), [])
	assert_eq(ResearchRules.missing(pack, base, "fletching", end_ms - 1).size(), 2)


func test_a_build_that_has_ended_meets_a_requirement() -> void:
	view["buildings"] = {}
	view["buildQueue"] = [BaseViews.build("b1", "barracks", 1, 60)]
	assert_eq(_reasons("archery"), ["PREREQUISITE_NOT_MET"])

	var base := BaseViews.state(view)
	assert_eq(ResearchRules.missing(pack, base, "archery", NOW_MS + 60_000), [])


func test_one_of_several_requirements_can_ask_for_several_buildings() -> void:
	view["research"] = {"archery": 1, "logistics": 1, "fletching": 1}
	view["buildings"] = {"farm": [1, 1, 0], "watchtower": [3, 1]}
	assert_eq(_reasons("fletching"), ["PREREQUISITE_NOT_MET"])
	var options := _missing("fletching")[0].any_of
	assert_eq([options[0].id, options[0].count], ["farm", 3])
	assert_eq([options[1].id, options[1].count], ["watchtower", 2])

	view["buildings"] = {"farm": [1, 1, 1], "watchtower": []}
	assert_eq(_reasons("fletching"), [])
	view["buildings"] = {"farm": [], "watchtower": [3, 2]}
	assert_eq(_reasons("fletching"), [])


func test_nothing_comes_after_the_last_level() -> void:
	view["research"] = {"archery": 2}
	assert_eq(_reasons("archery"), ["MAX_LEVEL_REACHED"])
	assert_eq(_missing("archery")[0].id, "archery")


func test_does_not_know_every_research() -> void:
	assert_eq(_reasons("alchemy"), ["UNKNOWN_RESEARCH"])
	assert_eq(_missing("alchemy")[0].id, "alchemy")
	assert_eq(ResearchRules.cost(pack, BaseViews.state(view), "alchemy", NOW_MS).resources, {})


func test_counts_what_has_come_in_since() -> void:
	view["resources"]["wood"] = BaseViews.resource(25, 1000, 3600)
	var base := BaseViews.state(view)

	assert_eq(ResearchRules.missing(pack, base, "logistics", NOW_MS + 4999).size(), 1)
	assert_eq(ResearchRules.missing(pack, base, "logistics", NOW_MS + 5000).size(), 0)


func _missing(research_id: String) -> Array[FourXMissing]:
	return ResearchRules.missing(pack, BaseViews.state(view), research_id, NOW_MS)


func _reasons(research_id: String) -> Array[String]:
	var reasons: Array[String] = []
	for entry: FourXMissing in _missing(research_id):
		reasons.append(entry.reason)
	return reasons
