extends RefCounted
## The places to gather from on the map of the fake server, and who has gathered there. They belong
## to the world and not to a player: whoever arrives first gathers, and the next one fights for the
## node, whoever looks first. It goes as in the engine's `replayNode`.

const FakeMarch := preload("fake_march.gd")
const FakeVisit := preload("fake_visit.gd")
const Fight := preload("fight.gd")
const Gathering := preload("../march/gathering.gd")
const NodeDefinition := preload("../pack/node_definition.gd")
const Pack := preload("../pack/pack.gd")

const MS_PER_SECOND := 1000

## Less than one can't be gathered, so a node with less is empty.
const LEAST_TO_GATHER := 1.0

var _pack: Pack
## Whether two bases are on one side right now: `func(base_id: String, other_id: String) -> bool`.
var _are_allied: Callable
## How a base shows itself right now, for a report: `func(base_id: String) -> Dictionary`.
var _profile_of: Callable
## By id.
var _nodes: Dictionary[String, NodeState] = {}
## The marches of all players that haven't arrived yet.
var _expected: Array[FakeVisit] = []
## Those that have, by their id.
var _arrived: Dictionary[String, FakeVisit] = {}


class NodeState:
	extends RefCounted
	var definition: NodeDefinition
	## What somebody who is gathering has so far still counts.
	var left: float
	## When it is full again, or 0 while something is left. Like on the engine, both stay as they are
	## after that moment, until the next march arrives.
	var full_ms := 0
	## Who is gathering, or null.
	var visit: FakeVisit
	## A base that was put there without units, or empty.
	var stand_in := ""

	func _init(of_the_pack: NodeDefinition) -> void:
		definition = of_the_pack
		left = definition.amount

	func occupied_by() -> String:
		return visit.base_id if visit else stand_in


func _init(pack: Pack, are_allied: Callable, profile_of: Callable) -> void:
	_pack = pack
	_are_allied = are_allied
	_profile_of = profile_of
	pack.replaced.connect(_take_nodes)
	_take_nodes()


## One that was there with an older pack keeps what is left in it.
func _take_nodes() -> void:
	for node_id: String in _pack.map.nodes:
		if node_id in _nodes:
			_nodes[node_id].definition = _pack.map.nodes[node_id]
		else:
			_nodes[node_id] = NodeState.new(_pack.map.nodes[node_id])


func expect(march: FakeMarch, base_id: String) -> void:
	var visit := FakeVisit.new()
	visit.march_id = march.id
	visit.base_id = base_id
	visit.node_id = march.node.id
	visit.army = march.army
	visit.modifiers = march.modifiers
	visit.gathering = march.gathering
	visit.arrives_ms = march.arrives_ms
	_expected.append(visit)


## Lets a march arrive that no base has sent. It carries and gathers like units without any help.
func add(base_id: String, node_id: String, army: Dictionary[String, int], arrives_ms: int) -> void:
	var march := FakeMarch.to_node(_nodes[node_id].definition, army)
	march.arrives_ms = arrives_ms
	march.gathering = Gathering.of(_pack, march.node, march.army, [])
	expect(march, base_id)


## For a march that turned around before it arrived.
func forget(march_id: String) -> void:
	_expected = _expected.filter(func(visit: FakeVisit) -> bool: return visit.march_id != march_id)


## Lets everybody arrive and leave who does so by `now_ms`, in the order of their time. Those who
## arrive at the same moment go by their ids. Who is allied and how everybody shows themselves
## counts as it is now. So this has to be called before any of it changes.
func settle_to(now_ms: int) -> void:
	var due := _expected.filter(func(visit: FakeVisit) -> bool: return visit.arrives_ms <= now_ms)
	due.sort_custom(
		func(first: FakeVisit, second: FakeVisit) -> bool:
			if first.arrives_ms == second.arrives_ms:
				return first.march_id < second.march_id
			return first.arrives_ms < second.arrives_ms
	)
	for visit: FakeVisit in due:
		_expected.erase(visit)
		_arrive(visit)
	for node: NodeState in _nodes.values():
		_let_go(node, now_ms)


## Tells a march of a base how it is getting on. It has to have arrived.
func tell(march: FakeMarch) -> void:
	var visit := _arrived[march.id]
	march.outcome = visit.outcome
	march.gathered = visit.gathered
	march.fight = visit.fight
	march.lost_at_node = visit.losses
	march.returns_ms = visit.leaves_ms + (march.arrives_ms - march.started_ms)


## The fights that a march had with those who came for its node, the first one first. It has to have
## arrived.
func defences_of(march_id: String) -> Array[FakeVisit.Defence]:
	return _arrived[march_id].defences


## Lets the march of a base leave now with what it has. It has to be gathering.
func call_back(march: FakeMarch, now_ms: int) -> void:
	_leave(_nodes[march.node.id], now_ms)
	tell(march)


func find(node_id: String) -> NodeState:
	return _nodes[node_id]


## Whoever is gathering goes on with what is left now, unless `stand_in` is another base. Then the
## march leaves with what it has, without a fight.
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


func _arrive(visit: FakeVisit) -> void:
	var node := _nodes[visit.node_id]
	_let_go(node, visit.arrives_ms)
	if node.full_ms > 0 and node.full_ms <= visit.arrives_ms:
		node.full_ms = 0
		node.left = node.definition.amount
	_arrived[visit.march_id] = visit
	visit.leaves_ms = visit.arrives_ms
	if node.full_ms > 0:
		visit.outcome = FakeMarch.NO_TARGET
	elif node.occupied_by() and _are_allied.call(visit.base_id, node.occupied_by()):
		visit.outcome = FakeMarch.OCCUPIED
	elif not node.visit or _wins_against(node, visit):
		# Whoever stands in for a march has no units, and is gone.
		node.stand_in = ""
		node.visit = visit
		visit.begin(node.left)


## Lets `coming` fight whoever is gathering, who leaves when that one wins.
func _wins_against(node: NodeState, coming: FakeVisit) -> bool:
	var holder := node.visit
	var at_ms := coming.arrives_ms
	var fight := Fight.between(_pack, coming.army, holder.army, coming.modifiers, holder.modifiers)
	var had := holder.carried_at(at_ms, node.left)
	holder.lose(_pack, fight.defender_losses, node.left, at_ms)

	var defence := FakeVisit.Defence.new()
	defence.attacker_march_id = coming.march_id
	defence.attacker_base_id = coming.base_id
	defence.attacker_profile = _profile_of.call(coming.base_id)
	defence.at_ms = at_ms
	defence.fight = fight
	defence.dropped = floori(had) - floori(holder.carried_at(at_ms, node.left))
	holder.defences.append(defence)

	if fight.winner != Fight.ATTACKER:
		coming.outcome = FakeMarch.FOUGHT
		coming.fight = fight
		holder.plan(node.left, at_ms)
		return false

	_leave(node, at_ms)
	coming.lose(_pack, fight.attacker_losses, node.left, at_ms)
	return true


## Lets the march at a node leave if its time has come.
func _let_go(node: NodeState, now_ms: int) -> void:
	if node.visit and node.visit.leaves_ms <= now_ms:
		_leave(node, node.visit.leaves_ms)


func _leave(node: NodeState, at_ms: int) -> void:
	var visit := node.visit
	visit.leave(node.left, at_ms)
	visit.outcome = FakeMarch.GATHERED
	node.visit = null
	node.left -= visit.gathered
	if node.left < LEAST_TO_GATHER:
		node.left = 0.0
		node.full_ms = at_ms + node.definition.respawn_seconds * MS_PER_SECOND
