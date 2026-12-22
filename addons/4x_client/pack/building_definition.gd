extends RefCounted
## A building of the content pack.

const BuildingLevel := preload("building_level.gd")
const JsonRecord := preload("../shared/json_record.gd")

var id: String
var starting_level: int

## Level 1 comes first.
var _levels: Array[BuildingLevel] = []


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	starting_level = entry.whole_number("startingLevel", 0)
	for level: JsonRecord in entry.records("levels"):
		_levels.append(BuildingLevel.new(level))


## Null for level 0, which is nothing yet, and above the last level.
func find_level(level: int) -> BuildingLevel:
	return _levels[level - 1] if level >= 1 and level <= _levels.size() else null
