extends RefCounted
## One of the places a base has for a building of the same kind.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

## What building here needs, besides what level 1 requires. Later levels don't need it.
var requires: Array[Requirement]


func _init(entry: JsonRecord) -> void:
	requires = Requirement.all_of(entry.records("requires", []))
