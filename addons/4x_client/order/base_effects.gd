extends RefCounted
## What everything that the base has changes for it outside of fights, as the engine's `baseEffects`
## lists it: the role, the VIP level, and the current level of every building and research. Perks
## have none.

const BaseState := preload("../base/base_state.gd")
const Pack := preload("../pack/pack.gd")


## By what the base has at `now_ms`. The base doesn't say its VIP level. `vip_level` is 0 as long as
## nobody knows it.
static func at(pack: Pack, base: BaseState, vip_level: int, now_ms: int) -> Array[FourXEffect]:
	# The engine adds up in this order, which can show in the last digit.
	var sources: Array[FourXBonus] = []
	sources.append(pack.roles.get(base.role))
	sources.append(pack.vip.find_bonus(vip_level))
	for building_id: String in pack.buildings:
		for level: int in base.levels_at(building_id, now_ms):
			var built := pack.buildings[building_id].find_level(level)
			sources.append(built.gives if built else null)
	for research_id: String in pack.research:
		var level := base.research_level_at(research_id, now_ms)
		var finished := pack.research[research_id].find_level(level)
		sources.append(finished.gives if finished else null)

	var effects: Array[FourXEffect] = []
	for source: FourXBonus in sources:
		if source:
			effects.append_array(source.effects)
	return effects
