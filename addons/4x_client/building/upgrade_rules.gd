extends RefCounted
## What an upgrade costs and when it can start, as the engine's `startUpgrade` decides it.

const BaseState := preload("../base/base_state.gd")
const BuildingLevel := preload("../pack/building_level.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
const QueueLimits := preload("../order/queue_limits.gd")


## Of the slot's next level. Nothing at the last one.
static func cost(
	pack: Pack, base: BaseState, building_id: String, slot: int, now_ms: int
) -> FourXCost:
	var level := _find_next_level(pack, base, building_id, slot, now_ms)
	if not level:
		return FourXCost.new({}, {}, 0)

	return FourXCost.new(level.cost, level.item_cost, level.build_seconds)


## Everything that is missing. The first entry has the code the server would refuse it with.
static func missing(
	pack: Pack, base: BaseState, building_id: String, slot: int, now_ms: int
) -> Array[FourXMissing]:
	if slot < 0:
		return [FourXMissing.new("BAD_REQUEST", building_id, slot)]
	if building_id not in pack.buildings:
		return [FourXMissing.new("UNKNOWN_BUILDING", building_id)]
	if pack.is_retired(Pack.BUILDINGS, building_id):
		return [FourXMissing.new("RETIRED", building_id)]
	var slots := pack.buildings[building_id].slots
	if slot >= slots.size():
		return [FourXMissing.new("UNKNOWN_SLOT", building_id, slot, slots.size())]

	var entries: Array[FourXMissing] = []
	var running := base.builds_at(now_ms)
	var queues := QueueLimits.builds(pack, base, now_ms)
	if running.size() >= queues:
		entries.append(FourXMissing.new("QUEUE_BUSY", "", running.size(), queues))
	var ordered := FourXBuild.new("", 0, building_id, slot, 0)
	if running.any(func(build: FourXBuild) -> bool: return build.is_like(ordered)):
		entries.append(FourXMissing.new("ALREADY_QUEUED", building_id))

	var level := _find_next_level(pack, base, building_id, slot, now_ms)
	if not level:
		entries.append(FourXMissing.new("MAX_LEVEL_REACHED", building_id))
		return entries

	if base.level_at(building_id, slot, now_ms) == 0:
		entries.append_array(OrderRules.unmet(base, slots[slot].requires, now_ms))
	entries.append_array(OrderRules.unmet(base, level.requires, now_ms))
	OrderRules.leave_out_retired(pack, base, entries, now_ms)
	entries.append_array(OrderRules.unpaid(base, level.cost, level.item_cost, 1, now_ms))
	return entries


static func _find_next_level(
	pack: Pack, base: BaseState, building_id: String, slot: int, now_ms: int
) -> BuildingLevel:
	if building_id not in pack.buildings:
		return null

	var building := pack.buildings[building_id]
	if slot < 0 or slot >= building.slots.size():
		return null

	return building.find_level(base.level_at(building_id, slot, now_ms) + 1)
