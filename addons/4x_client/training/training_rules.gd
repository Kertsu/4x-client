extends RefCounted
## What training costs and when it can start, as the engine's `startTraining` decides it.

const BaseState := preload("../base/base_state.gd")
const BuildingLevel := preload("../pack/building_level.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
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

	var unit := pack.units[unit_id]
	var running := _running_in(pack, base, unit.trained_in, now_ms)
	if running >= base.training_queues:
		entries.append(
			FourXMissing.new("TRAINING_BUSY", unit.trained_in, running, base.training_queues)
		)

	var building := _find_level(pack, base, unit, now_ms)
	if not building:
		entries.append(FourXMissing.new("TRAINING_BUILDING_NOT_BUILT", unit.trained_in, 1))
	elif building.train_capacity != BuildingLevel.NO_LIMIT and count > building.train_capacity:
		entries.append(
			FourXMissing.new(
				"TRAINING_CAPACITY_EXCEEDED", unit.trained_in, count, building.train_capacity
			)
		)

	entries.append_array(OrderRules.unmet(base, unit.requires, now_ms))
	entries.append_array(OrderRules.unpaid(base, unit.cost, unit.item_cost, count, now_ms))
	return entries


## Every building that trains has its own queue.
static func _running_in(pack: Pack, base: BaseState, building_id: String, now_ms: int) -> int:
	var count := 0
	for training: FourXTraining in base.trainings_at(now_ms):
		if (
			training.unit_id in pack.units
			and pack.units[training.unit_id].trained_in == building_id
		):
			count += 1

	return count


static func _find_level(
	pack: Pack, base: BaseState, unit: UnitDefinition, now_ms: int
) -> BuildingLevel:
	if unit.trained_in not in pack.buildings:
		return null

	return pack.buildings[unit.trained_in].find_level(base.level_at(unit.trained_in, now_ms))
