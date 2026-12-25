extends RefCounted
## What the pack says about one kind of chat.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

const DEFAULT_LONGEST_TEXT := 500
const DEFAULT_INTERVAL_SECONDS := 5

## In characters. One that is put together from several, such as a flag, counts as that many.
var longest_text: int
## How long a base waits after a message of its own before it posts there again.
var interval_seconds: int
## How many of the newest messages the server keeps.
var keep: int

## What a base needs to post. Reading needs nothing.
var requires: Array[Requirement]
## 0 when it asks for none.
var vip_level: int


func _init(entry: JsonRecord, default_keep: int) -> void:
	longest_text = entry.whole_number("maxLength", DEFAULT_LONGEST_TEXT)
	interval_seconds = entry.whole_number("postIntervalSeconds", DEFAULT_INTERVAL_SECONDS)
	keep = entry.whole_number("keep", default_keep)

	var asked := entry.record("requires", {})
	requires = Requirement.all_of(asked.records("levels", []))
	vip_level = asked.whole_number("vipLevel", 0)
