extends RefCounted
## Something that makes units stronger or weaker in a fight: one of the `modifiers` in the pack.

const CombatModifier := preload("combat_modifier.gd")
const JsonRecord := preload("../shared/json_record.gd")

const ALWAYS := "always"
const ATTACKING := "attacking"
const DEFENDING := "defending"

## What it changes, by the engine's name, such as `atk`.
var stat: String
## By how much. Those on the same stat add up.
var percent: float
## The units it is for, or empty for all of them. See `unit_definition.gd`.
var unit_class: String
## `ALWAYS`, or the engine's word for the only fights in which it counts.
var when: String


func _init(entry: JsonRecord) -> void:
	stat = entry.text("stat")
	percent = entry.number("percent")
	unit_class = entry.text("class", "")
	when = entry.text("when", ALWAYS)


## Those of an entry in the pack, such as a level of a research.
static func all_of(entry: JsonRecord) -> Array[CombatModifier]:
	var modifiers: Array[CombatModifier] = []
	for modifier: JsonRecord in entry.records("modifiers", []):
		modifiers.append(CombatModifier.new(modifier))
	return modifiers
