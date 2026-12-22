extends RefCounted
## What an upgrade costs and when it can start, as the engine's `startUpgrade` decides it.

const BaseState := preload("../base/base_state.gd")
const BuildingLevel := preload("../pack/building_level.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")


## Of the next level. Nothing at the last one.
static func cost(pack: Pack, base: BaseState, building_id: String, now_ms: int) -> FourXCost:
	var level := _find_next_level(pack, base, building_id, now_ms)
	if not level:
		return FourXCost.new({}, {}, 0)

	return FourXCost.new(level.cost, level.item_cost, level.build_seconds)


## Everything that is missing. The first entry has the code the server would refuse it with.
static func missing(
	pack: Pack, base: BaseState, building_id: String, now_ms: int
) -> Array[FourXMissing]:
	if building_id not in pack.buildings:
		return [FourXMissing.new("UNKNOWN_BUILDING", building_id)]

	var entries: Array[FourXMissing] = []
	var running := base.builds_at(now_ms)
	if running.size() >= base.build_queues:
		entries.append(FourXMissing.new("QUEUE_BUSY", "", running.size(), base.build_queues))
	if running.any(func(build: FourXBuild) -> bool: return build.building_id == building_id):
		entries.append(FourXMissing.new("ALREADY_QUEUED", building_id))

	var level := _find_next_level(pack, base, building_id, now_ms)
	if not level:
		entries.append(FourXMissing.new("MAX_LEVEL_REACHED", building_id))
		return entries

	entries.append_array(OrderRules.unmet(base, level.requires, now_ms))
	entries.append_array(OrderRules.unpaid(base, level.cost, level.item_cost, 1, now_ms))
	return entries


static func _find_next_level(
	pack: Pack, base: BaseState, building_id: String, now_ms: int
) -> BuildingLevel:
	if building_id not in pack.buildings:
		return null

	return pack.buildings[building_id].find_level(base.level_at(building_id, now_ms) + 1)
