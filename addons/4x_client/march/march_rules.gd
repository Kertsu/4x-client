extends RefCounted
## How long a march takes and when it can start, as the engine's `startMarch` and `startGather`
## decide it.

const ArmyRules := preload("army_rules.gd")
const BaseState := preload("../base/base_state.gd")
const Pack := preload("../pack/pack.gd")
const QueueLimits := preload("../order/queue_limits.gd")

const SHORTEST_SECONDS := 1


## One way, from the middle of a base to the middle of a tile. `place` is the tiles of the base.
static func travel_seconds(pack: Pack, place: Rect2i, tile: Vector2i) -> int:
	# A Vector2 has too few digits for this.
	var across := absf(place.position.x + (place.size.x - 1) / 2.0 - tile.x)
	var down := absf(place.position.y + (place.size.y - 1) / 2.0 - tile.y)
	return maxi(SHORTEST_SECONDS, ceili(_length(across, down) * pack.map.seconds_per_tile))


## Everything that is missing for a march to a hostile army. The first entry has the code the server
## would refuse it with.
static func missing(
	pack: Pack, base: BaseState, spawn_id: String, army: Dictionary[String, int], now_ms: int
) -> Array[FourXMissing]:
	if spawn_id not in pack.map.spawns:
		return [FourXMissing.new("UNKNOWN_SPAWN", spawn_id)]

	var entries: Array[FourXMissing] = []
	var hostile := pack.find_army_at(spawn_id)
	if hostile and hostile.is_rally_only:
		entries.append(FourXMissing.new("RALLY_REQUIRED", spawn_id))
	entries.append_array(_missing_to_leave(pack, base, army, now_ms))
	return entries


## The same for a march to a node.
static func missing_for_node(
	pack: Pack, base: BaseState, node_id: String, army: Dictionary[String, int], now_ms: int
) -> Array[FourXMissing]:
	if node_id not in pack.map.nodes:
		return [FourXMissing.new("UNKNOWN_NODE", node_id)]

	return _missing_to_leave(pack, base, army, now_ms)


## What every march needs, wherever it goes.
static func _missing_to_leave(
	pack: Pack, base: BaseState, army: Dictionary[String, int], now_ms: int
) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if army.is_empty():
		entries.append(FourXMissing.new("INVALID_COUNT"))

	entries.append_array(ArmyRules.missing(pack, army))
	var size := 0
	for unit_id: String in army:
		size += army[unit_id]

	var limit := QueueLimits.marches(pack, base, now_ms)
	if base.marches_out >= limit:
		entries.append(FourXMissing.new("MARCH_LIMIT_REACHED", "", base.marches_out, limit))
	var most_units := QueueLimits.march_size(pack, base, now_ms)
	if most_units != BaseState.NO_LIMIT and size > most_units:
		entries.append(FourXMissing.new("MARCH_SIZE_EXCEEDED", "", size, most_units))
	for unit_id: String in ArmyRules.unit_ids_of(army):
		var at_home := base.units_at(unit_id, now_ms)
		if at_home < army[unit_id]:
			entries.append(FourXMissing.new("INSUFFICIENT_UNITS", unit_id, army[unit_id], at_home))
	return entries


## The engine's `Math.hypot`. A plain root of the squares can be off in the last digit, and rounded
## up that is a whole second.
static func _length(across: float, down: float) -> float:
	var longest := maxf(across, down)
	if longest == 0.0:
		return 0.0

	var sum := 0.0
	var rounded_off := 0.0
	for side: float in [across, down]:
		var share := side / longest
		var next := share * share - rounded_off
		var total := sum + next
		rounded_off = (total - sum) - next
		sum = total
	return sqrt(sum) * longest
