extends RefCounted
## One goal of a quest and its reward. It either counts facts or asks for levels.

const FactRule := preload("fact_rule.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

## Null for a step that asks for levels.
var rule: FactRule
## The points it takes.
var target: int
## The levels it asks for. Empty for a step that counts.
var reach: Array[Requirement] = []

var reward: FourXReward
## What claiming it is worth to other quests that count claims.
var activity: int


func _init(entry: JsonRecord) -> void:
	if entry.has("reach"):
		reach = Requirement.all_of(entry.records("reach"))
	else:
		rule = FactRule.new(entry.record("count"))
		target = entry.whole_number("target")
	reward = FourXReward.of(entry.record("reward", {}))
	activity = entry.whole_number("activity", 0)
