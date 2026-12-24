extends RefCounted
## What research costs and when it can start, as the engine's `startResearch` decides it.

const BaseState := preload("../base/base_state.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
const QueueLimits := preload("../order/queue_limits.gd")
const ResearchLevel := preload("../pack/research_level.gd")


## Of the next level. Nothing at the last one.
static func cost(pack: Pack, base: BaseState, research_id: String, now_ms: int) -> FourXCost:
	var level := _find_next_level(pack, base, research_id, now_ms)
	if not level:
		return FourXCost.new({}, {}, 0)

	return FourXCost.new(level.cost, level.item_cost, level.research_seconds)


## Everything that is missing. The first entry has the code the server would refuse it with.
static func missing(
	pack: Pack, base: BaseState, research_id: String, now_ms: int
) -> Array[FourXMissing]:
	if research_id not in pack.research:
		return [FourXMissing.new("UNKNOWN_RESEARCH", research_id)]
	if pack.is_retired(Pack.RESEARCH, research_id):
		return [FourXMissing.new("RETIRED", research_id)]

	var entries: Array[FourXMissing] = []
	var running := base.researches_at(now_ms)
	var queues := QueueLimits.researches(pack, base, now_ms)
	if running.size() >= queues:
		entries.append(FourXMissing.new("RESEARCH_BUSY", "", running.size(), queues))
	if running.any(func(job: FourXResearch) -> bool: return job.research_id == research_id):
		entries.append(FourXMissing.new("ALREADY_QUEUED", research_id))

	var level := _find_next_level(pack, base, research_id, now_ms)
	if not level:
		entries.append(FourXMissing.new("MAX_LEVEL_REACHED", research_id))
		return entries

	entries.append_array(OrderRules.unmet(base, level.requires, now_ms))
	OrderRules.leave_out_retired(pack, base, entries, now_ms)
	entries.append_array(OrderRules.unpaid(base, level.cost, level.item_cost, 1, now_ms))
	return entries


static func _find_next_level(
	pack: Pack, base: BaseState, research_id: String, now_ms: int
) -> ResearchLevel:
	if research_id not in pack.research:
		return null

	return pack.research[research_id].find_level(base.research_level_at(research_id, now_ms) + 1)
