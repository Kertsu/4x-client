extends RefCounted
## One level of a building: what it costs to reach, and what it gives once built.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

var cost: Dictionary[String, float]
var item_cost: Dictionary[String, int]
var build_seconds: int
var requires: Array[Requirement]

var gives: FourXBuildingBonus


## `trains` is whether the pack has a unit that is trained in this building.
func _init(entry: JsonRecord, trains: bool) -> void:
	cost = entry.numbers("cost", {})
	item_cost = entry.whole_numbers("itemCost", {})
	build_seconds = entry.whole_number("buildSeconds")
	requires = Requirement.all_of(entry.records("requires", []))

	gives = FourXBuildingBonus.new(entry, trains)
