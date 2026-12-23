extends RefCounted
## The VIP levels of the pack's `vip.json`, and what a purchase gives towards them. A pack without
## VIP has no levels.

const CombatModifier := preload("combat_modifier.gd")
const Grants := preload("grants.gd")
const JsonRecord := preload("../shared/json_record.gd")

## The first one is level 0, which everybody has. Only the current one counts, so each has all that
## it gives.
var levels: Array[Level] = []

## By premium resource.
var _points_per_spent: Dictionary[String, int] = {}


class Level:
	extends RefCounted
	## Needed in all.
	var points: int
	var grants: Dictionary[String, int]
	var modifiers: Array[CombatModifier]
	## Null when it has none.
	var daily_reward: FourXReward


func _init(entry: JsonRecord) -> void:
	for listed: JsonRecord in entry.records("levels", []):
		var level := Level.new()
		level.points = listed.whole_number("points")
		level.grants = Grants.of(listed)
		level.modifiers = CombatModifier.all_of(listed)
		if listed.has("dailyReward"):
			level.daily_reward = FourXReward.of(listed.record("dailyReward"))
		levels.append(level)
	_points_per_spent = entry.whole_numbers("pointsPerPremiumSpent", {})


## 0 without VIP.
func last_level() -> int:
	return maxi(0, levels.size() - 1)


## The level of somebody with this many points.
func level_at(points: int) -> int:
	var reached := 0
	for level: int in levels.size():
		if levels[level].points <= points:
			reached = level
	return reached


## What a level gives every day. Null when that is nothing, and for a level that isn't there.
func daily_reward_at(level: int) -> FourXReward:
	return levels[level].daily_reward if level < levels.size() else null


## What each level grants.
func grants() -> Array[Dictionary]:
	var listed: Array[Dictionary] = []
	for level: Level in levels:
		listed.append(level.grants)
	return listed


## Rates and prices are whole numbers, so nothing is rounded.
func points_for_purchase(currency: String, price: int) -> int:
	return _points_per_spent.get(currency, 0) * price
