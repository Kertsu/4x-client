extends GutTest
## Which levels a player is told to go for, when the pack has taken one of several out.

const BaseViews := preload("res://tests/support/base_views.gd")
const ChangedPack := preload("res://tests/support/changed_pack.gd")
const OrderRules := preload("res://addons/4x_client/order/order_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const ResearchRules := preload("res://addons/4x_client/research/research_rules.gd")
const TrainingRules := preload("res://addons/4x_client/training/training_rules.gd")

const NOW_MS := BaseViews.AS_OF_MS

const HALL := ["building", "hall", 2]
const SHRINE := ["building", "shrine", 2]
const LORE := ["research", "lore", 2]

var pack: Pack


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content_retired"))


func test_names_only_what_can_still_be_reached() -> void:
	assert_eq(_left_of([SHRINE, HALL, LORE], {}), ["hall"])
	assert_eq(_left_of([HALL], {}), ["hall"])


func test_a_job_that_runs_still_gets_there() -> void:
	var build := {"buildQueue": [BaseViews.build("b", "shrine", 2, 10)]}
	assert_eq(_left_of([SHRINE, HALL, LORE], build), ["shrine", "hall"])
	var job := {"researchQueue": [BaseViews.research("r", "lore", 2, 10)]}
	assert_eq(_left_of([SHRINE, HALL, LORE], job), ["hall", "lore"])

	build = {"buildQueue": [BaseViews.build("b", "shrine", 1, 10)]}
	assert_eq(_left_of([SHRINE, HALL], build), ["hall"], "and no further")


## The engine takes no such pack, but another version of it may be on the server.
func test_says_something_when_nothing_is_left() -> void:
	assert_eq(_left_of([SHRINE, LORE], {}), ["shrine", "lore"])


## What a definition of the pack has isn't touched.
func test_changes_only_the_entry() -> void:
	var options := _options([SHRINE, HALL])
	var entry := FourXMissing.new("PREREQUISITE_NOT_MET")
	entry.any_of = options
	OrderRules.leave_out_retired(pack, BaseViews.state({}), [entry], NOW_MS)
	assert_eq([entry.any_of.size(), options.size()], [1, 2])


func test_units_and_research_name_only_what_can_still_be_reached() -> void:
	var changed := ChangedPack.new("res://tests/content_retired")
	var either := [
		{"anyOf": [{"buildingId": "shrine", "level": 1}, {"buildingId": "hall", "level": 2}]}
	]
	var units: Array = changed.content_of("units.json")
	units[0]["requires"] = either
	var research: Array = changed.content_of("research.json")
	research[0].levels[0]["requires"] = either
	pack = Pack.new(
		ChangedPack.new(
			"res://tests/content_retired", {"units.json": units, "research.json": research}
		)
	)
	var base := BaseViews.state({"buildings": {"hall": [1], "camp": [1]}})

	for missing: Array[FourXMissing] in [
		TrainingRules.missing(pack, base, "guard", 1, NOW_MS),
		ResearchRules.missing(pack, base, "tactics", NOW_MS),
	]:
		assert_eq([missing[0].reason, _ids_of(missing[0])], ["PREREQUISITE_NOT_MET", ["hall"]])


func _left_of(levels: Array, view: Dictionary) -> Array:
	var entry := FourXMissing.new("PREREQUISITE_NOT_MET")
	entry.any_of = _options(levels)
	OrderRules.leave_out_retired(pack, BaseViews.state(view), [entry], NOW_MS)
	return _ids_of(entry)


func _ids_of(entry: FourXMissing) -> Array:
	return entry.any_of.map(func(option: FourXLevelRequirement) -> String: return option.id)


func _options(levels: Array) -> Array[FourXLevelRequirement]:
	var options: Array[FourXLevelRequirement] = []
	for level: Array in levels:
		var kind: String = level[0]
		var id: String = level[1]
		var needed: int = level[2]
		options.append(FourXLevelRequirement.new(kind, id, needed, 1))
	return options
