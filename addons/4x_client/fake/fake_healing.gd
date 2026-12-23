extends RefCounted
## Healing on the fake server, as the engine's `startHeal` does it.

const FakeBase := preload("fake_base.gd")
const HealingRules := preload("../healing/healing_rules.gd")
const Pack := preload("../pack/pack.gd")


## Gives what the engine would refuse it for. Null when it has started.
static func start(pack: Pack, base: FakeBase, body: Dictionary, now_ms: int) -> FourXMissing:
	var unit_id: String = body.unitId
	var count: int = body.count
	var missing := HealingRules.missing(pack, base.to_state(), unit_id, count, now_ms)
	if not missing.is_empty():
		return missing[0]

	base.pay(HealingRules.price(pack, unit_id, count), {}, 1)
	var seconds := HealingRules.cost(pack, unit_id, count).seconds
	base.start_healing(unit_id, count, now_ms + seconds * FakeBase.MS_PER_SECOND)
	return null


## The same without a price, for units that weren't among the wounded. In a base that isn't founded
## yet, a job that is over is still in the list.
static func add(base: FakeBase, unit_id: String, count: int, ends_ms: int, now_ms: int) -> void:
	if base.healings.any(func(healing: FourXHealing) -> bool: return healing.ends_ms > now_ms):
		push_error("The fake server's base is healing units already.")
		return

	base.wounded[unit_id] = base.wounded.get(unit_id, 0) + count
	base.start_healing(unit_id, count, ends_ms)
