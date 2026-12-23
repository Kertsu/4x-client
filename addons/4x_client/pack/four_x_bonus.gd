class_name FourXBonus
extends RefCounted
## What something gives to the base for as long as the base has it: a role, a perk while it works,
## or one level of a building, of a research or of VIP.
##
## A level says what it gives in all, not what it adds to the one before, and only the level that
## the base has counts. What different things give adds up. The names are the engine's. There can be
## some that this version of the add-on doesn't know, so have words for those too.
##
## It comes from the game's pack and never changes. The dictionaries and lists are read-only, so
## work on a copy from [method Dictionary.duplicate].

const Grants := preload("grants.gd")
const JsonRecord := preload("../shared/json_record.gd")

## What it lets the base do more of, such as [code]buildQueues[/code], [code]marches[/code] or
## [code]shield[/code]. Some are a limit that isn't there until something gives one, such as
## [code]marchSize[/code], [code]rallySize[/code], [code]garrisonCapacity[/code] and
## [code]transferLoad[/code], so the first one takes something away.
var grants: Dictionary[String, int]:
	get:
		return _grants
## How much stronger it makes the units of the base in fights.
var modifiers: Array[FourXModifier]:
	get:
		return _modifiers
## What it changes for the base outside of fights, such as how fast it gathers.
var effects: Array[FourXEffect]:
	get:
		return _effects
## How many seconds more every help of an ally takes off a build.
var build_help_bonus_seconds: int:
	get:
		return _build_help_bonus_seconds

var _grants: Dictionary[String, int]
var _modifiers: Array[FourXModifier]
var _effects: Array[FourXEffect]
var _build_help_bonus_seconds: int


func _init(entry: JsonRecord) -> void:
	_grants = Grants.of(entry)
	_modifiers = FourXModifier.all_of(entry)
	_effects = FourXEffect.all_of(entry)
	_build_help_bonus_seconds = entry.whole_number("buildHelpBonusSeconds", 0)

	_grants.make_read_only()
	_modifiers.make_read_only()
	_effects.make_read_only()
