extends RefCounted
## A building of the content pack.

const BuildingLevel := preload("building_level.gd")
const BuildingSlot := preload("building_slot.gd")
const JsonRecord := preload("../shared/json_record.gd")

var id: String
## Of the first slot. The others start empty.
var starting_level: int
## The buildings of this kind a base may have, one entry each. One without a word about it has one.
var slots: Array[BuildingSlot] = []

## Level 1 comes first.
var _levels: Array[BuildingLevel] = []


## `trains` is whether the pack has a unit that is trained here.
func _init(entry: JsonRecord, trains: bool) -> void:
	id = entry.text("id")
	starting_level = entry.whole_number("startingLevel", 0)
	for slot: JsonRecord in entry.records("slots", [{}]):
		slots.append(BuildingSlot.new(slot))
	for level: JsonRecord in entry.records("levels"):
		_levels.append(BuildingLevel.new(level, trains))


func last_level() -> int:
	return _levels.size()


## Null for level 0, which is nothing yet, and above the last level.
func find_level(level: int) -> BuildingLevel:
	return _levels[level - 1] if level >= 1 and level <= _levels.size() else null
