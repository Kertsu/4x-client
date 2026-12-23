extends RefCounted
## Lets a march of the fake server leave, to a hostile army or to a node.

const FakeBase := preload("fake_base.gd")
const FakeMarch := preload("fake_march.gd")
const MarchRules := preload("../march/march_rules.gd")
const Pack := preload("../pack/pack.gd")


## Sends what `body` asks for, with the engine's fields. Gives what is missing, and only when that
## is nothing the march has left.
static func send(pack: Pack, base: FakeBase, body: Dictionary, now_ms: int) -> Array[FourXMissing]:
	var units: Dictionary = body.army
	var army: Dictionary[String, int] = {}
	army.assign(units)
	var state := base.to_state()
	var missing: Array[FourXMissing]
	var march: FakeMarch
	if "nodeId" in body:
		var node_id: String = body.nodeId
		missing = MarchRules.missing_for_node(pack, state, node_id, army, now_ms)
		if missing.is_empty():
			march = FakeMarch.to_node(pack.map.nodes[node_id], army)
	else:
		var spawn_id: String = body.spawnId
		missing = MarchRules.missing(pack, state, spawn_id, army, now_ms)
		if missing.is_empty():
			march = FakeMarch.new(pack.map.spawns[spawn_id], army)

	if march:
		base.send(march, MarchRules.travel_seconds(pack, state.place, march.tile()))
	return missing
