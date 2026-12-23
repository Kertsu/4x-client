class_name FourXAllianceRank
extends RefCounted
## A rank of the content pack that the leader of an alliance can give to its members. What it is
## called is the game's own text.

const JsonRecord := preload("../shared/json_record.gd")

## For a rank that everybody in an alliance can have.
const NO_CAP := 0

var id: String:
	get:
		return _id
## How many members of one alliance can have it at once. [constant NO_CAP] for any number.
var cap: int:
	get:
		return _cap
## What its members can do, by the names that [method FourXAlliances.can] takes.
var permissions: Array[String]:
	get:
		return _permissions

var _id: String
var _cap: int
var _permissions: Array[String] = []


func _init(entry: JsonRecord) -> void:
	_id = entry.text("id")
	_cap = entry.whole_number("cap", NO_CAP)
	for permission: Variant in entry.list("permissions", []):
		_permissions.append(str(permission))
	_permissions.make_read_only()
