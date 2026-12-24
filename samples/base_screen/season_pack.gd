extends "pricier_pack.gd"
## The pack of the sample as an operator would change it for a new season: nobody can build a
## hospital any more, the daily quest is gone, and another one starts a little later.

const BUILDINGS := "buildings"
const QUESTS := "quests"

const RETIRED_IDS: Array[String] = ["hospital", "daily-work"]
const NEW_QUEST_ID := "harvest-festival"

var _quest_starts: String


## `quest_starts_at` is in Unix seconds.
func _init(folder: String, more_food: int, quest_starts_at: int) -> void:
	super(folder, more_food)
	_quest_starts = Time.get_datetime_string_from_unix_time(quest_starts_at) + "Z"


func read_kind(kind: String, problems: Array[String]) -> Variant:
	var content: Variant = super(kind, problems)
	if kind == BUILDINGS:
		var buildings: Array = content
		_retire(buildings)
	elif kind == QUESTS:
		var quests: Array = content.quests
		_retire(quests)
		quests.push_front(_new_quest())
	return content


func read_files() -> Dictionary[String, PackedByteArray]:
	var files := super()
	for kind: String in [BUILDINGS, QUESTS]:
		files[kind + ".json"] = JSON.stringify(read_kind(kind, [])).to_utf8_buffer()
	return files


func _retire(entries: Array) -> void:
	for entry: Dictionary in entries:
		if entry.id in RETIRED_IDS:
			entry["retired"] = true


func _new_quest() -> Dictionary:
	var step := {
		"count": {"on": "building.upgraded", "points": 1},
		"target": 1,
		"reward": {"resources": {"gems": 3}},
	}
	return {"id": NEW_QUEST_ID, "reset": "none", "availableFrom": _quest_starts, "steps": [step]}
