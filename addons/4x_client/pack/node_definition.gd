extends RefCounted
## A place of the map where a resource can be gathered.

const JsonRecord := preload("../shared/json_record.gd")

const DEFAULT_LEVEL := 1

var id: String
var tile: Vector2i
var resource_id: String
var level: int
## What it holds when it is full.
var amount: float
## How much of it a march gathers in an hour, before anything makes it faster.
var rate_per_hour: float
## How long an empty one takes until it is full again.
var respawn_seconds: int


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	tile = Vector2i(entry.whole_number("x"), entry.whole_number("y"))
	resource_id = entry.text("resource")
	level = entry.whole_number("level", DEFAULT_LEVEL)
	amount = entry.number("amount")
	rate_per_hour = entry.number("ratePerHour")
	respawn_seconds = entry.whole_number("respawnSeconds")
