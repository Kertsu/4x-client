extends RefCounted
## A line-up that the player saved for one march, as the base has it.

const Formation := preload("formation.gd")
const JsonRecord := preload("../shared/json_record.gd")

## Units by their id, also more than the base has. Empty before the player saved one.
var army: Dictionary[String, int] = {}
## Whether it guards the base. The client can't change that yet, so it only sends it back.
var defends := false


func _init(units: Dictionary[String, int] = {}, is_guarding: bool = false) -> void:
	army = units
	defends = is_guarding


static func of(entry: JsonRecord) -> Formation:
	return Formation.new(entry.whole_numbers("army"), entry.flag("defends"))
