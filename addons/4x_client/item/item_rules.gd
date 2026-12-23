extends RefCounted
## When an item can be used, as the engine's `useItem` decides it.

const BaseState := preload("../base/base_state.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")

## Most items the engine takes in one request.
const MOST_ITEMS := 10_000

## More of a perk at once would only start it over.
const MOST_PERKS := 1


## Everything that is missing. The first entry has the code the server would refuse it with.
## `job` is what a speed-up is for, and null for any other item.
static func missing(
	pack: Pack, base: BaseState, item_id: String, count: int, job: FourXJob, now_ms: int
) -> Array[FourXMissing]:
	# It is never sent, so nothing the server would say about it matters.
	if item_id in pack.items and not pack.items[item_id].is_supported():
		return [FourXMissing.new(FourXResult.ITEM_NOT_SUPPORTED, item_id)]

	var entries: Array[FourXMissing] = []
	if count < 1 or count > MOST_ITEMS:
		entries.append(FourXMissing.new("BAD_REQUEST", item_id, count, MOST_ITEMS))
	if item_id not in pack.items:
		entries.append(FourXMissing.new("UNKNOWN_ITEM", item_id))
		return entries

	var item := pack.items[item_id]
	if item.effect == FourXItem.PERK and count > MOST_PERKS:
		entries.append(FourXMissing.new("INVALID_COUNT", item_id, count, MOST_PERKS))
	entries.append_array(OrderRules.unpaid(base, {}, {item_id: 1}, count, now_ms))
	if item.effect == FourXItem.SPEED_UP and not _can_speed_up(item, base, job, now_ms):
		entries.append(FourXMissing.new("INVALID_TARGET", item_id))
	return entries


## The running perk that using this item would end. Null when there is none, also for an item that
## is no perk.
static func perk_replaced_by(
	pack: Pack, base: BaseState, item_id: String, now_ms: int
) -> FourXPerk:
	if item_id not in pack.items or pack.items[item_id].effect != FourXItem.PERK:
		return null

	for perk: FourXPerk in base.perks_at(now_ms):
		if pack.perk_group_of(perk.item_id) == pack.perk_group_of(item_id):
			return perk

	return null


## Only a job that still runs, in a queue the item is for.
static func _can_speed_up(item: FourXItem, base: BaseState, job: FourXJob, now_ms: int) -> bool:
	var running := base.find_job(job.id) if job else null
	return running != null and running.ends_ms > now_ms and item.works_on(running.queue())
