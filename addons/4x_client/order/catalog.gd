extends RefCounted
## What of the pack is there for a player: everything but what was taken out, unless the base has
## some of that. That goes by the engine's `retiredHoldings`, but it is worked out here. So it can't
## differ from the pack that the client goes by.

const BaseState := preload("../base/base_state.gd")
const Pack := preload("../pack/pack.gd")


## A resource that is coming in counts as one that the base has. The amount arrives rounded down, so
## it is 0 until there is a whole one.
static func resource_ids(pack: Pack, base: BaseState, now_ms: int) -> Array[String]:
	return _there(
		pack,
		Pack.RESOURCES,
		pack.resources,
		func(id: String) -> bool:
			return base.amount_at(id, now_ms) > 0 or base.owes(id) or base.rate_of(id) > 0
	)


static func building_ids(pack: Pack, base: BaseState, now_ms: int) -> Array[String]:
	var building := base.builds_at(now_ms).map(
		func(build: FourXBuild) -> String: return build.building_id
	)
	return _there(
		pack,
		Pack.BUILDINGS,
		pack.buildings,
		func(id: String) -> bool:
			var levels := Array(base.levels_at(id, now_ms))
			return id in building or levels.any(func(level: int) -> bool: return level > 0)
	)


static func unit_ids(pack: Pack, base: BaseState, now_ms: int) -> Array[String]:
	var in_a_job: Array[String] = []
	for training: FourXTraining in base.trainings_at(now_ms):
		in_a_job.append(training.unit_id)
	for healing: FourXHealing in base.healings_at(now_ms):
		in_a_job.append(healing.unit_id)
	return _there(
		pack,
		Pack.UNITS,
		pack.units,
		func(id: String) -> bool:
			var is_at_home := base.units_at(id, now_ms) > 0 or base.wounded_of(id) > 0
			return is_at_home or id in in_a_job or base.is_on_a_march(id)
	)


static func research_ids(pack: Pack, base: BaseState, now_ms: int) -> Array[String]:
	var running := base.researches_at(now_ms).map(
		func(job: FourXResearch) -> String: return job.research_id
	)
	return _there(
		pack,
		Pack.RESEARCH,
		pack.research,
		func(id: String) -> bool: return id in running or base.research_level_at(id, now_ms) > 0
	)


static func item_ids(pack: Pack, base: BaseState, now_ms: int) -> Array[String]:
	var working := base.perks_at(now_ms).map(func(perk: FourXPerk) -> String: return perk.item_id)
	return _there(
		pack,
		Pack.ITEMS,
		pack.items,
		func(id: String) -> bool: return id in working or base.items_of(id) > 0
	)


static func role_ids(pack: Pack, base: BaseState) -> Array[String]:
	return _there(pack, Pack.ROLES, pack.roles, func(id: String) -> bool: return id == base.role)


## The ids of `definitions`, in the pack's order. `is_held` says whether the base has some of one:
## `func(id: String) -> bool`.
static func _there(
	pack: Pack, kind: String, definitions: Dictionary, is_held: Callable
) -> Array[String]:
	var ids: Array[String] = []
	for id: String in definitions:
		if not pack.is_retired(kind, id) or is_held.call(id):
			ids.append(id)
	return ids
