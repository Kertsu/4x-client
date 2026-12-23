extends RefCounted
## Which formations a base has and what one may be, as the engine's `setFormation` decides it.

const ArmyRules := preload("../march/army_rules.gd")
const BaseState := preload("../base/base_state.gd")
const Formation := preload("../base/formation.gd")
const Pack := preload("../pack/pack.gd")
const QueueLimits := preload("../order/queue_limits.gd")


## One for every march that the base may send at `now_ms`. When a perk has ended since the server's
## answer, the last ones are out of use. There are never more than the answer has, because nobody
## but the server knows the army of another one.
static func usable(pack: Pack, base: BaseState, now_ms: int) -> Array[Formation]:
	return base.formations().slice(0, maxi(0, QueueLimits.marches(pack, base, now_ms)))


## Everything that is missing. The first entry has the code the server would refuse it with.
static func missing(
	pack: Pack, base: BaseState, slot: int, army: Dictionary[String, int], now_ms: int
) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	var count := usable(pack, base, now_ms).size()
	if slot < 0 or slot >= count:
		entries.append(FourXMissing.new("UNKNOWN_FORMATION", "", slot, count))
	entries.append_array(ArmyRules.missing(pack, army))
	return entries


## The part of `army` that is at home and that the pack lets go. A unit of which nobody can go isn't
## in it, because the server takes no 0.
static func at_home(
	pack: Pack, base: BaseState, army: Dictionary[String, int], now_ms: int
) -> Dictionary[String, int]:
	var ready: Dictionary[String, int] = {}
	for unit_id: String in army:
		var count := mini(army[unit_id], base.units_at(unit_id, now_ms))
		if count > 0 and unit_id in pack.units and pack.units[unit_id].can_fight():
			ready[unit_id] = count
	return ready
