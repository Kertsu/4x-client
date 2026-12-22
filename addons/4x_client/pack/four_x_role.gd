class_name FourXRole
extends RefCounted
## A role of the content pack: a class that a player picks once, for good.

const Grants := preload("grants.gd")
const JsonRecord := preload("../shared/json_record.gd")

var id: String
## What it lets the base do more of, by the engine's names, such as [code]buildQueues[/code]. Empty
## for a role that only gives what the add-on doesn't show yet, such as strength in fights.
var grants: Dictionary[String, int]


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	grants = Grants.of(entry)
