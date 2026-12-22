extends RefCounted
## One level of a research: what it costs to reach, and what it gives once finished.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

var cost: Dictionary[String, float]
var item_cost: Dictionary[String, int]
var research_seconds: int
var requires: Array[Requirement]

## Jobs this level adds to what may run at once.
var build_queues: int
var training_queues: int
var research_queues: int


func _init(entry: JsonRecord) -> void:
	cost = entry.numbers("cost", {})
	item_cost = entry.whole_numbers("itemCost", {})
	research_seconds = entry.whole_number("researchSeconds")
	requires = Requirement.all_of(entry.records("requires", []))

	var grants := entry.record("grants", {})
	build_queues = grants.whole_number("buildQueues", 0)
	training_queues = grants.whole_number("trainingQueues", 0)
	research_queues = grants.whole_number("researchQueues", 0)
