extends RefCounted
## How much a march can carry and how fast it gathers, as the engine's `carryCapacity` and
## `replayNode` work it out. Both are fixed when it leaves.

const Gathering := preload("gathering.gd")
const NodeDefinition := preload("../pack/node_definition.gd")
const Pack := preload("../pack/pack.gd")

const PERCENT := 100.0
const MS_PER_HOUR := 3_600_000.0

## Whatever makes a march slower, this much of the node's rate is left.
const LEAST_SPEED_PERCENT := -99.0

## What it carries at most, not rounded.
var capacity: float
## How many percent more than its units alone that is.
var load_percent: float
var per_ms: float


static func of(
	pack: Pack, node: NodeDefinition, army: Dictionary[String, int], effects: Array[FourXEffect]
) -> Gathering:
	var faster := FourXEffect.total(effects, FourXEffect.GATHER_SPEED, node.resource_id)
	var gathering := Gathering.new()
	gathering.load_percent = FourXEffect.total(effects, FourXEffect.LOAD)
	gathering.capacity = _capacity_of(pack, army, gathering.load_percent)
	gathering.per_ms = (
		_raised(node.rate_per_hour, maxf(LEAST_SPEED_PERCENT, faster)) / MS_PER_HOUR
	)
	return gathering


static func capacity_of(
	pack: Pack, army: Dictionary[String, int], effects: Array[FourXEffect]
) -> float:
	return _capacity_of(pack, army, FourXEffect.total(effects, FourXEffect.LOAD))


## The same with other units, such as those that are left after a fight.
func with_army(pack: Pack, army: Dictionary[String, int]) -> Gathering:
	var gathering := Gathering.new()
	gathering.load_percent = load_percent
	gathering.capacity = _capacity_of(pack, army, load_percent)
	gathering.per_ms = per_ms
	return gathering


## What a march has after `ms` at a node that held at most `most` and that it leaves after
## `whole_ms`, full or because the node ran dry.
##
## At this speed it can't have been full before `whole_ms`. If it seems so, it got faster only after
## it had left, and then the time tells its real speed.
func gathered_after(ms: int, whole_ms: int, most: float) -> int:
	most = minf(most, capacity)
	var real_per_ms := per_ms
	if per_ms * (whole_ms - 1) >= most:
		real_per_ms = most / maxi(1, whole_ms)
	return floori(minf(most, real_per_ms * clampi(ms, 0, whole_ms)))


static func _capacity_of(pack: Pack, army: Dictionary[String, int], percent: float) -> float:
	var sum := 0.0
	for unit_id: String in army:
		if unit_id in pack.units:
			sum += army[unit_id] * pack.units[unit_id].carries
	return maxf(0.0, _raised(sum, percent))


## In the engine's order, or the last digit can differ, and rounded down that is a whole one.
static func _raised(value: float, percent: float) -> float:
	return value * (1 + percent / PERCENT)
