extends RefCounted
## A quest of the content pack.

const JsonRecord := preload("../shared/json_record.gd")
const QuestStep := preload("quest_step.gd")
const Requirement := preload("requirement.gd")

var id: String
## The engine's word for when it starts over: `daily`, `weekly` or `none`.
var reset: String
var requires: Array[Requirement]
## The quest whose rewards all have to be claimed first, or empty.
var after: String
var steps: Array[QuestStep] = []


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	reset = entry.text("reset")
	requires = Requirement.all_of(entry.records("requires", []))
	after = entry.text("after", "")
	for step: JsonRecord in entry.records("steps"):
		steps.append(QuestStep.new(step))
