extends RefCounted
## What everybody sees on the map of the fake server: who stands there, and what has happened to the
## armies and the places to gather from.

const Answer := preload("../connection/answer.gd")
const ArmyRules := preload("../march/army_rules.gd")
const FakeMap := preload("fake_map.gd")
const FakeNodes := preload("fake_nodes.gd")
const FakeProfiles := preload("fake_profiles.gd")
const FakeSpawns := preload("fake_spawns.gd")
const IsoTime := preload("../shared/iso_time.gd")
const JsonText := preload("../shared/json_text.gd")
const NodeDefinition := preload("../pack/node_definition.gd")
const Pack := preload("../pack/pack.gd")
const SpawnDefinition := preload("../pack/spawn_definition.gd")

const FOUND := 200
const BAD_REQUEST := 400
const NOT_FOUND := 404

## What says which tiles to show, and the least each can be.
const AREA_FIELDS: Dictionary[String, int] = {"x": 0, "y": 0, "width": 1, "height": 1}

var _pack: Pack
var _map: FakeMap
var _spawns: FakeSpawns
var _nodes: FakeNodes
var _profiles: FakeProfiles
## The tile where each base starts, by its id.
var _bases: Dictionary[String, Vector2i] = {}


func _init(
	pack: Pack, map: FakeMap, spawns: FakeSpawns, nodes: FakeNodes, profiles: FakeProfiles
) -> void:
	_pack = pack
	_map = map
	_spawns = spawns
	_nodes = nodes
	_profiles = profiles


func add_base(base_id: String, tile: Vector2i) -> void:
	_bases[base_id] = tile


func beat_spawn(spawn_id: String, back_ms: int, now_ms: int) -> void:
	if _knows(spawn_id, _pack.map.spawns):
		_spawns.settle_to(now_ms)
		_spawns.beat(spawn_id, back_ms)


func set_node(node_id: String, left: float, occupied_by: String, now_ms: int) -> void:
	if _knows(node_id, _pack.map.nodes):
		_nodes.set_left(node_id, left, occupied_by, now_ms)


func empty_node(node_id: String, full_ms: int, now_ms: int) -> void:
	if _knows(node_id, _pack.map.nodes):
		_nodes.empty(node_id, full_ms, now_ms)


## Lets a march of another base arrive at a node.
func add_march(
	base_id: String, node_id: String, army: Dictionary[String, int], arrives_ms: int, now_ms: int
) -> void:
	if not _profiles.has(base_id):
		push_error("The fake server has no base %s." % base_id)
		return
	if army.is_empty() or not ArmyRules.missing(_pack, army).is_empty():
		push_error("The army %s can't march." % army)
		return
	if _knows(node_id, _pack.map.nodes):
		_nodes.settle_to(now_ms)
		_nodes.add(base_id, node_id, army, arrives_ms)


## The engine's answer to `query`, what comes after the `?` of `/map`, with the fields this client
## reads.
func answer(query: String, now_ms: int) -> Answer:
	var fields: Dictionary[String, String] = {}
	for field: String in query.split("&"):
		fields[field.get_slice("=", 0)] = field.get_slice("=", 1)

	for field: String in AREA_FIELDS:
		var number: String = fields.get(field, "")
		if not number.is_valid_int() or number.to_int() < AREA_FIELDS[field]:
			return _refuse(BAD_REQUEST, "INVALID_VIEWPORT")

	var size := _pack.map.size
	var area := (
		Rect2i(
			fields["x"].to_int(),
			fields["y"].to_int(),
			fields["width"].to_int(),
			fields["height"].to_int()
		)
		. intersection(Rect2i(Vector2i.ZERO, size))
	)
	var most_tiles := _pack.map.most_tiles_at_once
	if most_tiles != _pack.map.NO_LIMIT and area.get_area() > most_tiles:
		return _refuse(BAD_REQUEST, "VIEWPORT_TOO_LARGE")
	if fields.get("worldId") != _map.world_id:
		return _refuse(NOT_FOUND, "UNKNOWN_WORLD")

	_spawns.settle_to(now_ms)
	_nodes.settle_to(now_ms)
	return Answer.of(FOUND, JsonText.of(_to_view(area, now_ms)))


## Whether `id` is there. A typo in a game's code is easy to miss otherwise.
func _knows(id: String, among: Dictionary) -> bool:
	if id not in among:
		push_error("The map of the fake server has no %s." % id)
	return id in among


func _to_view(area: Rect2i, now_ms: int) -> Dictionary:
	var bases := _bases.keys().filter(
		func(base_id: String) -> bool: return area.intersects(_tiles_of(base_id))
	)
	bases.sort_custom(
		func(left: String, right: String) -> bool: return _bases[left] < _bases[right]
	)
	var spawns := _pack.map.spawns.values().filter(
		func(spawn: SpawnDefinition) -> bool: return area.has_point(spawn.tile)
	)
	var nodes := _pack.map.nodes.values().filter(
		func(node: NodeDefinition) -> bool: return area.has_point(node.tile)
	)

	return {
		"asOf": IsoTime.from_unix_ms(now_ms),
		"baseSize": _pack.map.base_size,
		"bases": bases.map(_base_to_view),
		"spawns": spawns.map(_spawn_to_view.bind(now_ms)),
		"nodes": nodes.map(_node_to_view),
	}


func _tiles_of(base_id: String) -> Rect2i:
	return Rect2i(_bases[base_id], Vector2i.ONE * _pack.map.base_size)


func _base_to_view(base_id: String) -> Dictionary:
	var tile := _bases[base_id]
	return {"id": base_id, "x": tile.x, "y": tile.y, "profile": _profiles.to_view(base_id)}


func _spawn_to_view(spawn: SpawnDefinition, now_ms: int) -> Dictionary:
	var back_ms := _spawns.back_ms_of(spawn.id)
	return {
		"id": spawn.id,
		"encounterId": spawn.encounter_id,
		"level": spawn.level,
		"x": spawn.tile.x,
		"y": spawn.tile.y,
		"up": now_ms >= back_ms,
		"respawnsAt": _moment_after(now_ms, back_ms),
	}


func _node_to_view(node: NodeDefinition) -> Dictionary:
	var state := _nodes.find(node.id)
	return {
		"id": node.id,
		"resource": node.resource_id,
		"x": node.tile.x,
		"y": node.tile.y,
		"left": state.left,
		"occupiedBy": _or_null(state.occupied_by()),
		"respawnsAt": _moment_after(0, state.full_ms),
	}


## The engine has null for what isn't there.
func _or_null(text: String) -> Variant:
	if text:
		return text
	return null


func _moment_after(now_ms: int, moment_ms: int) -> Variant:
	if moment_ms > now_ms:
		return IsoTime.from_unix_ms(moment_ms)
	return null


func _refuse(status: int, code: String) -> Answer:
	return Answer.of(status, JSON.stringify({"error": code, "message": "refused for the map"}))
