class_name FourXRole
extends FourXBonus
## A role of the content pack, with what it gives: a class that a player picks once, for good.

var id: String:
	get:
		return _id

var _id: String


func _init(entry: JsonRecord) -> void:
	super(entry)
	_id = entry.text("id")
