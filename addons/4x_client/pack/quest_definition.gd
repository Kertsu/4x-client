extends RefCounted
## A quest of the content pack.

const JsonRecord := preload("../shared/json_record.gd")
const QuestStep := preload("quest_step.gd")
const Requirement := preload("requirement.gd")

const NEVER := "none"
const NEVER_MS := 9_223_372_036_854_775_807

var id: String
## The engine's word for when it starts over: `daily`, `weekly` or `NEVER`.
var reset: String
var requires: Array[Requirement]
## The quest whose rewards all have to be claimed first, or empty.
var after: String
var steps: Array[QuestStep] = []
## When it starts. 0 for one that the pack gives no moment.
var begins_ms: int
## When the server took it out, or `NEVER_MS`. Only the fake server knows: the pack doesn't say it.
var retired_ms := NEVER_MS


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	reset = entry.text("reset")
	requires = Requirement.all_of(entry.records("requires", []))
	after = entry.text("after", "")
	begins_ms = entry.pack_moment_ms("availableFrom", 0)
	for step: JsonRecord in entry.records("steps"):
		steps.append(QuestStep.new(step))
