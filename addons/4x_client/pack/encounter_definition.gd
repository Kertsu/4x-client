extends RefCounted
## A hostile army of the content pack, in all its levels.

const EncounterLevel := preload("encounter_level.gd")
const JsonRecord := preload("../shared/json_record.gd")

var id: String

## Level 1 comes first.
var _levels: Array[EncounterLevel] = []


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	for level: JsonRecord in entry.records("levels"):
		_levels.append(EncounterLevel.new(level))


## Null for a level the pack doesn't have.
func find_level(level: int) -> EncounterLevel:
	return _levels[level - 1] if level >= 1 and level <= _levels.size() else null
