extends RefCounted
## One level of a building: what it costs to reach, and what it gives once built.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

const NO_LIMIT := 0

var cost: Dictionary[String, float]
var item_cost: Dictionary[String, int]
var build_seconds: int
var requires: Array[Requirement]

var production_per_hour: Dictionary[String, float]
var consumption_per_hour: Dictionary[String, float]
var storage: Dictionary[String, float]
## Most units in one training order here, or `NO_LIMIT`.
var train_capacity: int
## Jobs this level adds to what may run at once.
var build_queues: int
var training_queues: int
var research_queues: int


func _init(entry: JsonRecord) -> void:
	cost = entry.numbers("cost", {})
	item_cost = entry.whole_numbers("itemCost", {})
	build_seconds = entry.whole_number("buildSeconds")
	requires = Requirement.all_of(entry.records("requires", []))

	production_per_hour = entry.numbers("productionPerHour", {})
	consumption_per_hour = entry.numbers("consumptionPerHour", {})
	storage = entry.numbers("storage", {})
	train_capacity = entry.whole_number("trainCapacity", NO_LIMIT)

	var grants := entry.record("grants", {})
	build_queues = grants.whole_number("buildQueues", 0)
	training_queues = grants.whole_number("trainingQueues", 0)
	research_queues = grants.whole_number("researchQueues", 0)
