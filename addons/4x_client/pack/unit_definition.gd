extends RefCounted
## A unit of the content pack.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

var id: String
## What one of them costs and takes.
var cost: Dictionary[String, float]
var item_cost: Dictionary[String, int]
var train_seconds: int
## The building that trains it.
var trained_in: String
var requires: Array[Requirement]


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	cost = entry.numbers("trainCost", {})
	item_cost = entry.whole_numbers("itemCost", {})
	train_seconds = entry.whole_number("trainSeconds")
	trained_in = entry.text("trainedIn")
	requires = Requirement.all_of(entry.records("requires", []))
