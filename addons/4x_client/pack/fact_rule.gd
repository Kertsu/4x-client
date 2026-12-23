extends RefCounted
## Which facts count for something, such as a step of a quest, and how much each is worth.

const JsonRecord := preload("../shared/json_record.gd")

## The kind of fact, by the engine's name.
var on: String
## What a fact has to be like, by attribute: a value, a list of values of which one is enough, or
## `min` and `max`. All of them have to fit.
var where: Dictionary
## The points for a fact, or for every `each` of its attribute `per`, when that isn't empty.
var points: int
var per := ""
var each := 1.0


func _init(entry: JsonRecord) -> void:
	on = entry.text("on")
	where = entry.raw("where", {})
	if entry.raw("points") is not Dictionary:
		points = entry.whole_number("points")
		return

	var share := entry.record("points")
	points = share.whole_number("points")
	per = share.text("per")
	each = share.number("each", 1.0)
