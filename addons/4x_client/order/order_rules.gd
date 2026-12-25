extends RefCounted
## What every order checks, in the order the engine checks it.

const BaseState := preload("../base/base_state.gd")
const Pack := preload("../pack/pack.gd")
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


## The same with the code `reason`, for what isn't an order on the base.
static func unmet_as(
	reason: String, pack: Pack, base: BaseState, requirements: Array[Requirement], now_ms: int
) -> Array[FourXMissing]:
	var missing := unmet(base, requirements, now_ms)
	leave_out_retired(pack, base, missing, now_ms)
	for entry: FourXMissing in missing:
		entry.reason = reason
	return missing


## Leaves in `missing` what the player can still do about it. Of several levels that are each
## enough, one can be of a building or a research that was taken out, for those who have it already.
## Nobody else gets there, but for a job that still runs.
static func leave_out_retired(
	pack: Pack, base: BaseState, missing: Array[FourXMissing], now_ms: int
) -> void:
	for entry: FourXMissing in missing:
		var possible := entry.any_of.filter(
			func(option: FourXLevelRequirement) -> bool:
				return not _is_retired(pack, option) or _is_coming(base, option, now_ms)
		)
		if not possible.is_empty():
			entry.any_of = possible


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


static func _is_retired(pack: Pack, option: FourXLevelRequirement) -> bool:
	var is_building := option.kind == FourXLevelRequirement.BUILDING
	return pack.is_retired(Pack.BUILDINGS if is_building else Pack.RESEARCH, option.id)


static func _is_coming(base: BaseState, option: FourXLevelRequirement, now_ms: int) -> bool:
	if option.kind == FourXLevelRequirement.BUILDING:
		return base.builds_at(now_ms).any(
			func(build: FourXBuild) -> bool:
				return build.building_id == option.id and build.level >= option.level
		)

	return base.researches_at(now_ms).any(
		func(job: FourXResearch) -> bool:
			return job.research_id == option.id and job.level >= option.level
	)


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
