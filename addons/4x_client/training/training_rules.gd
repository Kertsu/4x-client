extends RefCounted
## What training costs and when it can start, as the engine's `startTraining` decides it.

const BaseState := preload("../base/base_state.gd")
const BuildingLevel := preload("../pack/building_level.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
const QueueLimits := preload("../order/queue_limits.gd")
const UnitDefinition := preload("../pack/unit_definition.gd")

## Most units the engine takes in one order.
const MOST_UNITS := 10_000


static func cost(pack: Pack, unit_id: String, count: int) -> FourXCost:
	if unit_id not in pack.units:
		return FourXCost.new({}, {}, 0)

	var unit := pack.units[unit_id]
	return FourXCost.new(unit.cost, unit.item_cost, unit.train_seconds, count)


## Everything that is missing. The first entry has the code the server would refuse it with.
static func missing(
	pack: Pack, base: BaseState, unit_id: String, count: int, now_ms: int
) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if count < 1 or count > MOST_UNITS:
		entries.append(FourXMissing.new("BAD_REQUEST", unit_id, count, MOST_UNITS))
	if unit_id not in pack.units:
		entries.append(FourXMissing.new("UNKNOWN_UNIT", unit_id))
		return entries
	if pack.is_retired(Pack.UNITS, unit_id):
		entries.append(FourXMissing.new("RETIRED", unit_id))
		return entries

	var unit := pack.units[unit_id]
	var running := _running_in(pack, base, unit.trained_in, now_ms)
	var queues := QueueLimits.trainings(pack, base, now_ms)
	if running >= queues:
		entries.append(FourXMissing.new("TRAINING_BUSY", unit.trained_in, running, queues))

	var built := _built_levels(pack, base, unit, now_ms)
	var capacity := _capacity_of(built)
	if built.is_empty():
		entries.append(FourXMissing.new("TRAINING_BUILDING_NOT_BUILT", unit.trained_in, 1))
	elif count > capacity:
		entries.append(
			FourXMissing.new("TRAINING_CAPACITY_EXCEEDED", unit.trained_in, count, capacity)
		)

	entries.append_array(OrderRules.unmet(base, unit.requires, now_ms))
	OrderRules.leave_out_retired(pack, base, entries, now_ms)
	entries.append_array(OrderRules.unpaid(base, unit.cost, unit.item_cost, count, now_ms))
	return entries


## Every kind of building that trains has its own queue, however many of them there are.
static func _running_in(pack: Pack, base: BaseState, building_id: String, now_ms: int) -> int:
	var count := 0
	for training: FourXTraining in base.trainings_at(now_ms):
		if (
			training.unit_id in pack.units
			and pack.units[training.unit_id].trained_in == building_id
		):
			count += 1

	return count


## The level of every building that can train it, one for each slot that isn't empty.
static func _built_levels(
	pack: Pack, base: BaseState, unit: UnitDefinition, now_ms: int
) -> Array[BuildingLevel]:
	var built: Array[BuildingLevel] = []
	if unit.trained_in not in pack.buildings:
		return built

	for current: int in base.levels_at(unit.trained_in, now_ms):
		var level := pack.buildings[unit.trained_in].find_level(current)
		if level:
			built.append(level)

	return built


## What they train in one order together. One without a limit lifts it for all.
static func _capacity_of(built: Array[BuildingLevel]) -> int:
	var capacity := 0
	for level: BuildingLevel in built:
		if level.gives.train_capacity == FourXBuildingBonus.UNLIMITED:
			return FourXBuildingBonus.UNLIMITED
		capacity += level.gives.train_capacity

	return capacity
