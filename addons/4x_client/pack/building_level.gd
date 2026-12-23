extends RefCounted
## One level of a building: what it costs to reach, and what it gives once built.

const CombatModifier := preload("combat_modifier.gd")
const Grants := preload("grants.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

const NO_LIMIT := 0

var cost: Dictionary[String, float]
var item_cost: Dictionary[String, int]
var build_seconds: int
var requires: Array[Requirement]

var production_per_hour: Dictionary[String, float]
var consumption_per_hour: Dictionary[String, float]
var storage: Dictionary[String, float]
## Most units in one training order here, or `NO_LIMIT`.
var train_capacity: int
## What this level lets the base do more of, by the engine's names.
var grants: Dictionary[String, int]
## How much stronger it makes the units of the base in fights.
var modifiers: Array[CombatModifier]


func _init(entry: JsonRecord) -> void:
	cost = entry.numbers("cost", {})
	item_cost = entry.whole_numbers("itemCost", {})
	build_seconds = entry.whole_number("buildSeconds")
	requires = Requirement.all_of(entry.records("requires", []))

	production_per_hour = entry.numbers("productionPerHour", {})
	consumption_per_hour = entry.numbers("consumptionPerHour", {})
	storage = entry.numbers("storage", {})
	train_capacity = entry.whole_number("trainCapacity", NO_LIMIT)

	grants = Grants.of(entry)
	modifiers = CombatModifier.all_of(entry)
