class_name FourXModifier
extends RefCounted
## Something that makes units stronger or weaker in a fight: one of the `modifiers` in the pack. It
## never changes.

const JsonRecord := preload("../shared/json_record.gd")

const ALWAYS := "always"
const ATTACKING := "attacking"
const DEFENDING := "defending"

# What the rules of a fight need. Another one is of a newer engine.
const _KNOWN_STATS := ["hp", "atk", "def", "speed"]

## What it changes, by the engine's name: [code]hp[/code], [code]atk[/code], [code]def[/code],
## [code]speed[/code], or one that this version of the add-on doesn't know.
var stat: String:
	get:
		return _stat
## By how many percent. Below 0 it makes them weaker. Those on the same stat add up.
var percent: float:
	get:
		return _percent
## The class of the units it is for, as the pack names it. Empty when it is for all of them.
var unit_class: String:
	get:
		return _unit_class
## In which fights it counts: [constant ALWAYS], [constant ATTACKING], [constant DEFENDING], or
## another word of the engine, such as [code]rallying[/code] or [code]garrisoning[/code].
var when: String:
	get:
		return _when

var _stat: String
var _percent: float
var _unit_class: String
var _when: String


func _init(entry: JsonRecord) -> void:
	_stat = entry.text("stat")
	_percent = entry.number("percent")
	_unit_class = entry.text("class", "")
	_when = entry.text("when", ALWAYS)


## Those of an entry in the pack, such as a level of a research. One of a kind that a newer engine
## has is kept with what can be read of it, and left out when it has no name.
static func all_of(entry: JsonRecord) -> Array[FourXModifier]:
	var modifiers: Array[FourXModifier] = []
	for listed: JsonRecord in entry.records("modifiers", []):
		var is_known: bool = listed.raw("stat") in _KNOWN_STATS
		var modifier := FourXModifier.new(listed if is_known else listed.without_complaints())
		if modifier.stat:
			modifiers.append(modifier)
	return modifiers
