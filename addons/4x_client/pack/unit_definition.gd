extends RefCounted
## A unit of the content pack.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

## What a unit is in a fight, and what it has when the pack leaves that out.
const STATS: Dictionary[String, Variant] = {"hp": null, "atk": null, "def": 0, "speed": 0}

var id: String
## What one of them costs and takes.
var cost: Dictionary[String, float]
var item_cost: Dictionary[String, int]
var train_seconds: int
## The building that trains it.
var trained_in: String
var requires: Array[Requirement]
## For what counts only for some units. Empty for a unit without one.
var unit_class: String
## Its strength by the engine's names, those in `STATS`. Empty for a unit that can't fight.
var stats: Dictionary[String, float] = {}
## How much one of them can carry home from a place to gather from.
var carries := 0.0


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	cost = entry.numbers("trainCost", {})
	item_cost = entry.whole_numbers("itemCost", {})
	train_seconds = entry.whole_number("trainSeconds")
	trained_in = entry.text("trainedIn")
	requires = Requirement.all_of(entry.records("requires", []))
	unit_class = entry.text("class", "")
	if entry.has("stats"):
		var strength := entry.record("stats")
		for stat: String in STATS:
			stats[stat] = strength.number(stat, STATS[stat])
		carries = strength.number("load", 0)


func can_fight() -> bool:
	return not stats.is_empty()
