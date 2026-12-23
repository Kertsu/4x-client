extends RefCounted
## One level of a research: what it costs to reach, and what it gives once finished.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

var cost: Dictionary[String, float]
var item_cost: Dictionary[String, int]
var research_seconds: int
var requires: Array[Requirement]

var gives: FourXBonus


func _init(entry: JsonRecord) -> void:
	cost = entry.numbers("cost", {})
	item_cost = entry.whole_numbers("itemCost", {})
	research_seconds = entry.whole_number("researchSeconds")
	requires = Requirement.all_of(entry.records("requires", []))

	gives = FourXBonus.new(entry)
