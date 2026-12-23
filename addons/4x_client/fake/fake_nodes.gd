extends RefCounted
## The places to gather from on the map of the fake server, and who has gathered there. They belong
## to the world and not to a player: whoever arrives first gathers, whoever looks first.
##
## Nobody fights for a node here. Whoever finds somebody else there turns around, as on the engine
## among those of one side.

const FakeMarch := preload("fake_march.gd")
const Gathering := preload("../march/gathering.gd")
const NodeDefinition := preload("../pack/node_definition.gd")
const Pack := preload("../pack/pack.gd")

const MS_PER_SECOND := 1000

## Less than one can't be gathered, so a node with less is empty.
const LEAST_TO_GATHER := 1.0

## By id.
var _nodes: Dictionary[String, NodeState] = {}
## The marches of all players that haven't arrived yet.
var _expected: Array[Visit] = []
## Those that have, by their id.
var _arrived: Dictionary[String, Visit] = {}


## A march at a node, or on its way there.
class Visit:
	extends RefCounted
	var march_id: String
	var base_id: String
	var node_id: String
	var gathering: Gathering
	var arrives_ms: int
	## When it leaves if nothing happens, or when it has left.
	var leaves_ms: int
	## One of a `FakeMarch`. Empty until it has left.
	var outcome := ""
	var gathered := 0

	## Changes when it leaves by what the node holds. Nobody leaves before `now_ms`.
	func plan(left: float, now_ms: int) -> void:
		var most := minf(gathering.capacity, left)
		leaves_ms = maxi(now_ms, arrives_ms + ceili(most / gathering.per_ms))


class NodeState:
	extends RefCounted
	var definition: NodeDefinition
	## What somebody who is gathering has so far still counts.
	var left: float
	## When it is full again, or 0 while something is left. Like on the engine, both stay as they are
	## after that moment, until the next march arrives.
	var full_ms := 0
	## Who is gathering, or null.
	var visit: Visit
	## A base that was put there without a march, or empty.
	var stand_in := ""

	func _init(of_the_pack: NodeDefinition) -> void:
		definition = of_the_pack
		left = definition.amount

	func occupied_by() -> String:
		return visit.base_id if visit else stand_in


func _init(pack: Pack) -> void:
	for node_id: String in pack.map.nodes:
		_nodes[node_id] = NodeState.new(pack.map.nodes[node_id])


func expect(march: FakeMarch, base_id: String) -> void:
	var visit := Visit.new()
	visit.march_id = march.id
	visit.base_id = base_id
	visit.node_id = march.node.id
	visit.gathering = march.gathering
	visit.arrives_ms = march.arrives_ms
	_expected.append(visit)


## For a march that turned around before it arrived.
func forget(march_id: String) -> void:
	_expected = _expected.filter(func(visit: Visit) -> bool: return visit.march_id != march_id)


## Lets everybody arrive and leave who does so by `now_ms`, in the order of their time. Those who
## arrive at the same moment go by their ids.
func settle_to(now_ms: int) -> void:
	var due := _expected.filter(func(visit: Visit) -> bool: return visit.arrives_ms <= now_ms)
	due.sort_custom(
		func(first: Visit, second: Visit) -> bool:
			if first.arrives_ms == second.arrives_ms:
				return first.march_id < second.march_id
			return first.arrives_ms < second.arrives_ms
	)
	for visit: Visit in due:
		_expected.erase(visit)
		_arrive(visit)
	for node: NodeState in _nodes.values():
		_let_go(node, now_ms)


## Tells a march of a base how it is getting on. It has to have arrived.
func tell(march: FakeMarch) -> void:
	var visit := _arrived[march.id]
	march.outcome = visit.outcome
	march.gathered = visit.gathered
	march.returns_ms = visit.leaves_ms + (march.arrives_ms - march.started_ms)


## Lets the march of a base leave now with what it has. It has to be gathering.
func call_back(march: FakeMarch, now_ms: int) -> void:
	_leave(_nodes[march.node.id], now_ms)
	tell(march)


func find(node_id: String) -> NodeState:
	return _nodes[node_id]


## Whoever is gathering goes on with what is left now, unless `stand_in` is another base. Then the
## march leaves with what it has.
func set_left(node_id: String, left: float, stand_in: String, now_ms: int) -> void:
	settle_to(now_ms)
	var node := _nodes[node_id]
	if node.visit and stand_in not in ["", node.visit.base_id]:
		_leave(node, now_ms)
	node.left = left
	node.full_ms = 0
	node.stand_in = "" if node.visit else stand_in
	if node.visit:
		node.visit.plan(left, now_ms)


## Whoever is gathering leaves with what they have.
func empty(node_id: String, full_ms: int, now_ms: int) -> void:
	settle_to(now_ms)
	var node := _nodes[node_id]
	if node.visit:
		_leave(node, now_ms)
	node.left = 0.0
	node.full_ms = full_ms
	node.stand_in = ""


func _arrive(visit: Visit) -> void:
	var node := _nodes[visit.node_id]
	_let_go(node, visit.arrives_ms)
	if node.full_ms > 0 and node.full_ms <= visit.arrives_ms:
		node.full_ms = 0
		node.left = node.definition.amount
	_arrived[visit.march_id] = visit
	visit.leaves_ms = visit.arrives_ms
	if node.full_ms > 0:
		visit.outcome = FakeMarch.NO_TARGET
	elif node.occupied_by():
		visit.outcome = FakeMarch.OCCUPIED
	else:
		node.visit = visit
		visit.plan(node.left, visit.arrives_ms)


## Lets the march at a node leave if its time has come.
func _let_go(node: NodeState, now_ms: int) -> void:
	if node.visit and node.visit.leaves_ms <= now_ms:
		_leave(node, node.visit.leaves_ms)


func _leave(node: NodeState, at_ms: int) -> void:
	var visit := node.visit
	var by_time := visit.gathering.per_ms * (at_ms - visit.arrives_ms)
	visit.leaves_ms = at_ms
	visit.outcome = FakeMarch.GATHERED
	visit.gathered = floori(minf(minf(visit.gathering.capacity, node.left), by_time))
	node.visit = null
	node.left -= visit.gathered
	if node.left < LEAST_TO_GATHER:
		node.left = 0.0
		node.full_ms = at_ms + node.definition.respawn_seconds * MS_PER_SECOND
