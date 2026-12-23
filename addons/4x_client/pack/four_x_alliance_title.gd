class_name FourXAllianceTitle
extends RefCounted
## A title of the content pack that the leader of an alliance can give to its members, such as a
## post with few seats. What it is called is the game's own text.

const JsonRecord := preload("../shared/json_record.gd")

var id: String:
	get:
		return _id
## How many members of one alliance can have it at once.
var seats: int:
	get:
		return _seats
## The lowest rank that a member needs for it. Empty when any will do.
var min_rank_id: String:
	get:
		return _min_rank_id

var _id: String
var _seats: int
var _min_rank_id: String


func _init(entry: JsonRecord) -> void:
	_id = entry.text("id")
	_seats = entry.whole_number("seats")
	_min_rank_id = entry.text("minRank", "")
