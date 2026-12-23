extends RefCounted
## What buildings make and use over time, by the engine's rules.
##
## Only the fake server needs this. A client goes by the rates the server tells it, because the
## server can have reasons for them that the client doesn't know.

const BuildingLevel := preload("../pack/building_level.gd")
const Pack := preload("../pack/pack.gd")

const MS_PER_SECOND := 1000.0
const SECONDS_PER_HOUR := 3600.0

## Amounts this close to zero or a limit count as there, so no rounding dust is left over.
const DUST := 1e-9

## Every step fills or empties at least one resource. This only stops a pack that never settles.
const MOST_STEPS := 1000


static func storages(
	pack: Pack, levels: Dictionary[String, PackedInt32Array]
) -> Dictionary[String, float]:
	var found: Dictionary[String, float] = {}
	for resource_id: String in pack.resources:
		found[resource_id] = pack.resources[resource_id].default_storage
	for level: BuildingLevel in built(pack, levels):
		for resource_id: String in level.gives.storage:
			found[resource_id] += level.gives.storage[resource_id]

	return found


## Net amounts per second.
##
## A building that uses something runs fully or not at all. It stops when one of its inputs is empty
## and would go on falling, or when everything it makes is full and would go on rising.
static func rates(
	pack: Pack, levels: Dictionary[String, PackedInt32Array], amounts: Dictionary[String, float]
) -> Dictionary[String, float]:
	var limits := storages(pack, levels)
	var running := built(pack, levels)
	var net := _net_rates(pack, running)

	var has_stopped_one := true
	while has_stopped_one:
		has_stopped_one = false
		for level: BuildingLevel in running.duplicate():
			if level.gives.consumption_per_hour.is_empty():
				continue
			if _is_starved(level, amounts, net) or _is_full(level, amounts, net, limits):
				# Two at the same level are the same object here, and it doesn't matter which one goes.
				running.erase(level)
				net = _net_rates(pack, running)
				has_stopped_one = true

	return net


## The amounts at `to_ms`. The rates only change when a resource fills up or runs out, so it goes
## from one such moment to the next.
static func advanced(
	pack: Pack,
	levels: Dictionary[String, PackedInt32Array],
	start: Dictionary[String, float],
	from_ms: int,
	to_ms: int
) -> Dictionary[String, float]:
	var limits := storages(pack, levels)
	var amounts := start
	var at_ms := float(from_ms)

	for step: int in MOST_STEPS:
		if at_ms >= to_ms:
			break
		var net := rates(pack, levels, amounts)
		var seconds := minf(
			(to_ms - at_ms) / MS_PER_SECOND, _seconds_to_next_limit(amounts, net, limits)
		)
		amounts = _accrued(amounts, net, limits, seconds)
		at_ms = minf(to_ms, at_ms + seconds * MS_PER_SECOND)

	return amounts


## The current level of every building that is built, also of several of one kind.
static func built(pack: Pack, levels: Dictionary[String, PackedInt32Array]) -> Array[BuildingLevel]:
	var found: Array[BuildingLevel] = []
	for building_id: String in pack.buildings:
		found.append_array(built_of(pack, building_id, levels))

	return found


## The same of one kind of building.
static func built_of(
	pack: Pack, building_id: String, levels: Dictionary[String, PackedInt32Array]
) -> Array[BuildingLevel]:
	var found: Array[BuildingLevel] = []
	for current: int in levels.get(building_id, PackedInt32Array()):
		var level := pack.buildings[building_id].find_level(current)
		if level:
			found.append(level)

	return found


static func _net_rates(pack: Pack, running: Array[BuildingLevel]) -> Dictionary[String, float]:
	var net: Dictionary[String, float] = {}
	for resource_id: String in pack.resources:
		net[resource_id] = 0.0
	for level: BuildingLevel in running:
		for resource_id: String in level.gives.production_per_hour:
			net[resource_id] += level.gives.production_per_hour[resource_id] / SECONDS_PER_HOUR
		for resource_id: String in level.gives.consumption_per_hour:
			net[resource_id] -= level.gives.consumption_per_hour[resource_id] / SECONDS_PER_HOUR

	return net


static func _is_starved(
	level: BuildingLevel, amounts: Dictionary[String, float], net: Dictionary[String, float]
) -> bool:
	for resource_id: String in level.gives.consumption_per_hour:
		if amounts.get(resource_id, 0.0) <= 0.0 and net[resource_id] < 0.0:
			return true

	return false


static func _is_full(
	level: BuildingLevel,
	amounts: Dictionary[String, float],
	net: Dictionary[String, float],
	limits: Dictionary[String, float]
) -> bool:
	for resource_id: String in level.gives.production_per_hour:
		if amounts.get(resource_id, 0.0) < limits[resource_id] or net[resource_id] <= 0.0:
			return false

	return not level.gives.production_per_hour.is_empty()


static func _seconds_to_next_limit(
	amounts: Dictionary[String, float],
	net: Dictionary[String, float],
	limits: Dictionary[String, float]
) -> float:
	var soonest := INF
	for resource_id: String in amounts:
		var amount := amounts[resource_id]
		var rate := net[resource_id]
		if rate < 0.0 and amount > 0.0:
			soonest = minf(soonest, amount / -rate)
		elif rate > 0.0 and amount < limits[resource_id]:
			soonest = minf(soonest, (limits[resource_id] - amount) / rate)

	return soonest


## Rising amounts stop at the limit and falling ones at zero. What was above the limit, stays.
static func _accrued(
	start: Dictionary[String, float],
	net: Dictionary[String, float],
	limits: Dictionary[String, float],
	seconds: float
) -> Dictionary[String, float]:
	var amounts: Dictionary[String, float] = {}
	for resource_id: String in start:
		var limit := limits[resource_id]
		var amount := start[resource_id]
		if net[resource_id] > 0.0 and amount >= limit:
			amounts[resource_id] = amount
			continue

		amount += net[resource_id] * seconds
		if net[resource_id] > 0.0:
			amounts[resource_id] = limit if amount >= limit - DUST else amount
		else:
			amounts[resource_id] = 0.0 if amount <= DUST else amount

	return amounts
