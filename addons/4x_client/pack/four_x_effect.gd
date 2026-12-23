class_name FourXEffect
extends RefCounted
## Something that changes for a base outside of fights: one of the `effects` in the pack.
## It never changes.

const JsonRecord := preload("../shared/json_record.gd")

## The types that a rule of the client needs.
const LOAD := "load"
const GATHER_SPEED := "gatherSpeed"

## What it changes, by the engine's name, such as [code]load[/code], [code]gatherSpeed[/code] or
## [code]hospitalCapacity[/code]. It can be one that this version of the add-on doesn't know.
var type: String:
	get:
		return _type
## By how many percent, also below 0. Those of the same type add up. For [code]transferTax[/code]
## it is points on top of the tax: 5 makes 15 % out of 10 %, and less is better.
var percent: float:
	get:
		return _percent
## The only resource it is for, as [code]gatherSpeed[/code] can have one. Empty when it is for all
## of them, and for a type that isn't about resources.
var resource_id: String:
	get:
		return _resource_id

var _type: String
var _percent: float
var _resource_id: String


func _init(entry: JsonRecord) -> void:
	_type = entry.text("type")
	_percent = entry.number("percent", 0)
	_resource_id = entry.text("resource", "")


## Those of an entry in the pack, such as a role. Each is kept with what can be read of it, and only
## left out when it has no name.
static func all_of(entry: JsonRecord) -> Array[FourXEffect]:
	var effects: Array[FourXEffect] = []
	for listed: JsonRecord in entry.records("effects", []):
		var effect := FourXEffect.new(listed.without_complaints())
		if effect.type:
			effects.append(effect)
	return effects


## What those of one type in `effects` come to, in percent. One for a single resource only counts
## for that.
static func total(effects: Array[FourXEffect], of_type: String, for_resource: String = "") -> float:
	var percent_in_all := 0.0
	for effect: FourXEffect in effects:
		if effect.type == of_type and effect.resource_id in ["", for_resource]:
			percent_in_all += effect.percent
	return percent_in_all
