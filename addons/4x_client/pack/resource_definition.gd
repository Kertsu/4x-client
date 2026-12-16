extends RefCounted
## A resource of the content pack.

const JsonRecord := preload("../shared/json_record.gd")

var id: String
var starting: float
## What a base can hold without any building. `INF` for a premium resource, which has no limit.
var default_storage: float


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	starting = entry.number("starting", 0)
	default_storage = INF if entry.flag("premium", false) else entry.number("defaultStorage")
