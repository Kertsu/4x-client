extends RefCounted
## One level of a research: what it costs to reach, and what it gives once finished.

const Grants := preload("grants.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

var cost: Dictionary[String, float]
var item_cost: Dictionary[String, int]
var research_seconds: int
var requires: Array[Requirement]

## What this level lets the base do more of, by the engine's names.
var grants: Dictionary[String, int]


func _init(entry: JsonRecord) -> void:
	cost = entry.numbers("cost", {})
	item_cost = entry.whole_numbers("itemCost", {})
	research_seconds = entry.whole_number("researchSeconds")
	requires = Requirement.all_of(entry.records("requires", []))

	grants = Grants.of(entry)
