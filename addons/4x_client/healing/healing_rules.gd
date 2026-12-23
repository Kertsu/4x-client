extends RefCounted
## What healing costs and when it can start, as the engine's `startHeal` decides it.

const BaseState := preload("../base/base_state.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")

## Most units the engine takes in one order.
const MOST_UNITS := 10_000

## Jobs that may run at once. Nothing adds to it.
const QUEUES := 1

const PERCENT := 100.0


static func cost(pack: Pack, unit_id: String, count: int) -> FourXCost:
	if unit_id not in pack.units:
		return FourXCost.new({}, {}, 0)

	var seconds := _share_of(pack.units[unit_id].train_seconds * count, pack.healing.time_percent)
	return FourXCost.new(price(pack, unit_id, count), {}, int(seconds))


## The resources for all of them together, without those it takes nothing of. It takes no items,
## also when training does.
static func price(pack: Pack, unit_id: String, count: int) -> Dictionary[String, float]:
	var shares: Dictionary[String, float] = {}
	var training_cost := pack.units[unit_id].cost
	for resource_id: String in training_cost:
		var share := _share_of(training_cost[resource_id] * count, pack.healing.cost_percent)
		if share > 0.0:
			shares[resource_id] = share

	return shares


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

	var running := base.healings_at(now_ms).size()
	if running >= QUEUES:
		entries.append(FourXMissing.new("HEAL_BUSY", "", running, QUEUES))
	var wounded := base.wounded_of(unit_id)
	if wounded < count:
		entries.append(FourXMissing.new("INSUFFICIENT_WOUNDED", unit_id, count, wounded))

	entries.append_array(OrderRules.unpaid(base, price(pack, unit_id, count), {}, 1, now_ms))
	return entries


## `percent` % of what training takes, rounded up. The engine uses floats for this, too, and in this
## order. So where a tiny rest makes it one more, it is one more here.
static func _share_of(amount: float, percent: float) -> float:
	return ceilf(amount * percent / PERCENT)
