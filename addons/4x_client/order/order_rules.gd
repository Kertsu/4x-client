extends RefCounted
## What every order checks, in the order the engine checks it.

const BaseState := preload("../base/base_state.gd")
const Requirement := preload("../pack/requirement.gd")


## The requirements the base doesn't meet yet.
static func unmet(
	base: BaseState, requirements: Array[Requirement], now_ms: int
) -> Array[FourXMissing]:
	var missing: Array[FourXMissing] = []
	for requirement: Requirement in requirements:
		if not _is_met(base, requirement, now_ms):
			var entry := FourXMissing.new("PREREQUISITE_NOT_MET")
			entry.any_of = requirement.any_of
			missing.append(entry)

	return missing


## What the base can't pay of `count` times the cost.
static func unpaid(
	base: BaseState,
	resource_cost: Dictionary[String, float],
	item_cost: Dictionary[String, int],
	count: int,
	now_ms: int
) -> Array[FourXMissing]:
	var missing: Array[FourXMissing] = []
	for resource_id: String in resource_cost:
		var price := resource_cost[resource_id] * count
		var amount := base.amount_at(resource_id, now_ms)
		if amount < price:
			missing.append(
				FourXMissing.new(
					"INSUFFICIENT_RESOURCES", resource_id, ceili(price), floori(amount)
				)
			)
	for item_id: String in item_cost:
		var price := item_cost[item_id] * count
		var owned := base.items_of(item_id)
		if owned < price:
			missing.append(FourXMissing.new("INSUFFICIENT_ITEMS", item_id, price, owned))

	return missing


static func _is_met(base: BaseState, requirement: Requirement, now_ms: int) -> bool:
	for option: FourXLevelRequirement in requirement.any_of:
		var levels := (
			base.levels_at(option.id, now_ms)
			if option.kind == FourXLevelRequirement.BUILDING
			else PackedInt32Array([base.research_level_at(option.id, now_ms)])
		)
		var reached := 0
		for level: int in levels:
			if level >= option.level:
				reached += 1
		if reached >= option.count:
			return true

	return false
