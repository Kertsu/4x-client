extends RefCounted
## A research of the content pack.

const JsonRecord := preload("../shared/json_record.gd")
const ResearchLevel := preload("research_level.gd")

var id: String

## Level 1 comes first.
var _levels: Array[ResearchLevel] = []


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	for level: JsonRecord in entry.records("levels"):
		_levels.append(ResearchLevel.new(level))


func last_level() -> int:
	return _levels.size()


## Null for level 0, which is nothing yet, and above the last level.
func find_level(level: int) -> ResearchLevel:
	return _levels[level - 1] if level >= 1 and level <= _levels.size() else null
