extends RefCounted
## How this screen says what a role, a perk or a level gives. A game has its own words and icons for
## the engine's names.

const NAMES: Dictionary[String, String] = {
	"buildQueues": "builds at once",
	"trainingQueues": "trainings at once",
	"researchQueues": "researches at once",
}


## All that something gives.
static func given(bonus: FourXBonus) -> String:
	var parts: PackedStringArray = []
	var numbers := _numbers_of(bonus)
	for name: String in numbers:
		var sign_of_it := "+" if numbers[name] > 0 else ""
		parts.append("%s%s %s" % [sign_of_it, _amount(numbers[name]), name])

	return "nothing" if parts.is_empty() else ", ".join(parts)


## Only what changes with the next level. `now` is null while there is no level yet. Empty when
## there is no next one.
static func next_level(now: FourXBonus, next: FourXBonus) -> String:
	if not next:
		return ""

	var before: Dictionary[String, float] = {}
	if now:
		before = _numbers_of(now)
	var after := _numbers_of(next)
	var parts: PackedStringArray = []
	for name: String in after.merged(before):
		var old: float = before.get(name, 0.0)
		var new: float = after.get(name, 0.0)
		if old != new:
			parts.append("%s → %s %s" % [_amount(old), _amount(new), name])

	return "Next level: %s" % ("the same" if parts.is_empty() else ", ".join(parts))


## Every number of it, by what it is about. Those about the same thing add up.
static func _numbers_of(bonus: FourXBonus) -> Dictionary[String, float]:
	var numbers: Dictionary[String, float] = {}
	if bonus is FourXBuildingBonus:
		var building: FourXBuildingBonus = bonus
		_add_building(numbers, building)

	for grant: String in bonus.grants:
		var name: String = NAMES.get(grant, grant)
		_add(numbers, name, bonus.grants[grant])
	for modifier: FourXModifier in bonus.modifiers:
		var units := " of %s" % modifier.unit_class if modifier.unit_class else ""
		var fights := " when %s" % modifier.when if modifier.when != FourXModifier.ALWAYS else ""
		_add(numbers, "%% %s%s%s" % [modifier.stat, units, fights], modifier.percent)
	for effect: FourXEffect in bonus.effects:
		var resource := " of %s" % effect.resource_id if effect.resource_id else ""
		_add(numbers, "%% %s%s" % [effect.type, resource], effect.percent)
	_add(numbers, "seconds from every help of an ally", bonus.build_help_bonus_seconds)

	if bonus is FourXVipBonus:
		var vip: FourXVipBonus = bonus
		_add_vip(numbers, vip.daily_reward)
	return numbers


static func _add_building(numbers: Dictionary[String, float], bonus: FourXBuildingBonus) -> void:
	for resource_id: String in bonus.production_per_hour:
		_add(numbers, "%s made per hour" % resource_id, bonus.production_per_hour[resource_id])
	for resource_id: String in bonus.consumption_per_hour:
		_add(numbers, "%s used per hour" % resource_id, bonus.consumption_per_hour[resource_id])
	for resource_id: String in bonus.storage:
		_add(numbers, "room for %s" % resource_id, bonus.storage[resource_id])
	for resource_id: String in bonus.protected:
		_add(numbers, "%s safe from attackers" % resource_id, bonus.protected[resource_id])

	var is_unlimited := bonus.train_capacity >= FourXBuildingBonus.UNLIMITED
	_add(numbers, "units in one training", INF if is_unlimited else float(bonus.train_capacity))
	_add(numbers, "beds for the wounded", bonus.hospital_capacity)
	_add(numbers, "% of the losses only wounded", bonus.wounded_percent)


static func _add_vip(numbers: Dictionary[String, float], daily: FourXReward) -> void:
	if not daily:
		return

	for resource_id: String in daily.resources:
		_add(numbers, "%s every day" % resource_id, daily.resources[resource_id])
	for item_id: String in daily.items:
		_add(numbers, "× %s every day" % item_id, daily.items[item_id])


static func _add(numbers: Dictionary[String, float], name: String, amount: float) -> void:
	if amount != 0.0:
		numbers[name] = numbers.get(name, 0.0) + amount


static func _amount(number: float) -> String:
	return "no limit" if is_inf(number) else String.num(number).trim_suffix(".0")
