extends RefCounted
## A place of the map where a hostile army stands.

const JsonRecord := preload("../shared/json_record.gd")

var id: String
var tile: Vector2i
var encounter_id: String
var level: int
## How long a beaten army is gone.
var respawn_seconds: int


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	tile = Vector2i(entry.whole_number("x"), entry.whole_number("y"))
	encounter_id = entry.text("encounterId")
	level = entry.whole_number("level")
	respawn_seconds = entry.whole_number("respawnSeconds")
