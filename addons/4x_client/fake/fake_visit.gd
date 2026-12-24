extends RefCounted
## A march at a node of the fake server, or on its way there.

const Fight := preload("fight.gd")
const Gathering := preload("../march/gathering.gd")
const Pack := preload("../pack/pack.gd")

var march_id: String
var base_id: String
var node_id: String
## The units that are left of it.
var army: Dictionary[String, int]
## What makes them stronger, how much they can carry and how fast they gather. All of it is as it
## was when the march left.
var modifiers: Array[FourXModifier] = []
var gathering: Gathering
var arrives_ms: int
## When it leaves if nothing happens, or when it has left.
var leaves_ms: int

## One of a `FakeMarch`. Empty until it has left.
var outcome := ""
var gathered := 0
## Whom it lost for the node, also 0 of a unit. Those of a march that never had it are in `fight`.
var losses: Dictionary[String, int] = {}
## The fight in which it didn't get the node, or null.
var fight: Fight
## The fights in which somebody else came for the node, the first one first.
var defences: Array[Defence] = []

## What it had at `_since_ms`. It has gathered on from there.
var _carried := 0.0
var _since_ms: int


## A fight that a march at a node had with one that came for it.
class Defence:
	extends RefCounted
	var attacker_march_id: String
	var attacker_base_id: String
	## How the attacker showed themselves then, as the engine writes it.
	var attacker_profile: Dictionary
	var at_ms: int
	var fight: Fight
	## What the march had and couldn't carry any more. It stays in the node.
	var dropped: int


## Gets the node, which holds `left`.
func begin(left: float) -> void:
	_carried = 0.0
	_since_ms = arrives_ms
	plan(left, arrives_ms)


## Changes when it leaves by what the node holds. Nobody leaves before `now_ms`.
func plan(left: float, now_ms: int) -> void:
	var to_gather := minf(gathering.capacity, left) - _carried
	leaves_ms = maxi(now_ms, _since_ms + ceili(to_gather / gathering.per_ms))


## Loses `fallen`. The others go on with what it has. If that is more than they can carry, they drop
## the rest, because `carried_at` never gives more.
func lose(pack: Pack, fallen: Dictionary[String, int], left: float, at_ms: int) -> void:
	_carried = carried_at(at_ms, left)
	_since_ms = at_ms
	army = _without(army, fallen)
	for unit_id: String in fallen:
		losses[unit_id] = losses.get(unit_id, 0) + fallen[unit_id]
	gathering = gathering.with_army(pack, army)


func leave(left: float, at_ms: int) -> void:
	gathered = floori(carried_at(at_ms, left))
	leaves_ms = at_ms


## Not rounded.
func carried_at(at_ms: int, left: float) -> float:
	var by_time := _carried + gathering.per_ms * (at_ms - _since_ms)
	return minf(minf(gathering.capacity, left), by_time)


static func _without(
	units: Dictionary[String, int], fallen: Dictionary[String, int]
) -> Dictionary[String, int]:
	var standing: Dictionary[String, int] = {}
	for unit_id: String in units:
		var count: int = units[unit_id] - fallen.get(unit_id, 0)
		if count > 0:
			standing[unit_id] = count
	return standing
