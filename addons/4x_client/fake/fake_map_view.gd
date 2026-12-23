extends RefCounted
## What everybody sees on the map of the fake server: who stands there, and what has happened to the
## armies and the places to gather from.

const Answer := preload("../connection/answer.gd")
const FakeMap := preload("fake_map.gd")
const FakeSpawns := preload("fake_spawns.gd")
const IsoTime := preload("../shared/iso_time.gd")
const NodeDefinition := preload("../pack/node_definition.gd")
const Pack := preload("../pack/pack.gd")
const SpawnDefinition := preload("../pack/spawn_definition.gd")

const FOUND := 200
const BAD_REQUEST := 400
const NOT_FOUND := 404

## How the engine names a base: this, and then the start of its id.
const NAME_START := "Base-"
const LONGEST_ID_IN_NAME := 8

## What says which tiles to show, and the least each can be.
const AREA_FIELDS: Dictionary[String, int] = {"x": 0, "y": 0, "width": 1, "height": 1}

var _pack: Pack
var _map: FakeMap
var _spawns: FakeSpawns
## By base id, with the fields of the engine's answer.
var _bases: Dictionary[String, Dictionary] = {}
var _nodes: Dictionary[String, NodeStatus] = {}


## A node that isn't full.
class NodeStatus:
	extends RefCounted
	var left := 0.0
	var occupied_by := ""
	## When it is full again, or 0 while something is left.
	var full_ms := 0


func _init(pack: Pack, map: FakeMap, spawns: FakeSpawns) -> void:
	_pack = pack
	_map = map
	_spawns = spawns


## `name` is the engine's own when it is empty.
func add_base(base_id: String, tile: Vector2i, name: String = "") -> void:
	var id_length := mini(LONGEST_ID_IN_NAME, _pack.profile.longest_name - NAME_START.length())
	_bases[base_id] = {
		"id": base_id,
		"x": tile.x,
		"y": tile.y,
		"profile": {"name": name if name else NAME_START + base_id.left(id_length)},
	}
	set_profile(base_id, _pack.profile.default_avatar, "", "", "")


func set_profile(
	base_id: String, avatar: String, frame: String, motto: String, alliance_tag: String
) -> void:
	if not _knows(base_id, _bases):
		return

	var profile: Dictionary = _bases[base_id]["profile"]
	profile["avatar"] = avatar
	profile["frame"] = _or_null(frame)
	profile["motto"] = _or_null(motto)
	profile["allianceTag"] = _or_null(alliance_tag)


func beat_spawn(spawn_id: String, back_ms: int, now_ms: int) -> void:
	if _knows(spawn_id, _pack.map.spawns):
		_spawns.settle_to(now_ms)
		_spawns.beat(spawn_id, back_ms)


func set_node(node_id: String, left: float, occupied_by: String) -> void:
	var status := NodeStatus.new()
	status.left = left
	status.occupied_by = occupied_by
	if _knows(node_id, _pack.map.nodes):
		_nodes[node_id] = status


func empty_node(node_id: String, full_ms: int) -> void:
	var status := NodeStatus.new()
	status.full_ms = full_ms
	if _knows(node_id, _pack.map.nodes):
		_nodes[node_id] = status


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
	return Answer.of(FOUND, JSON.stringify(_to_view(area, now_ms)))


## Whether `id` is there. A typo in a game's code is easy to miss otherwise.
func _knows(id: String, among: Dictionary) -> bool:
	if id not in among:
		push_error("The map of the fake server has no %s." % id)
	return id in among


func _to_view(area: Rect2i, now_ms: int) -> Dictionary:
	var bases := _bases.values().filter(
		func(base: Dictionary) -> bool: return area.intersects(_tiles_of(base))
	)
	bases.sort_custom(
		func(left: Dictionary, right: Dictionary) -> bool:
			return _tiles_of(left).position < _tiles_of(right).position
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
		"bases": bases,
		"spawns": spawns.map(_spawn_to_view.bind(now_ms)),
		"nodes": nodes.map(_node_to_view.bind(now_ms)),
	}


func _tiles_of(base: Dictionary) -> Rect2i:
	var x: int = base["x"]
	var y: int = base["y"]
	return Rect2i(Vector2i(x, y), Vector2i.ONE * _pack.map.base_size)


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


func _node_to_view(node: NodeDefinition, now_ms: int) -> Dictionary:
	var view := {
		"id": node.id,
		"resource": node.resource_id,
		"x": node.tile.x,
		"y": node.tile.y,
		"left": node.amount,
		"occupiedBy": null,
		"respawnsAt": null,
	}
	var status: NodeStatus = _nodes.get(node.id)
	if status and (status.full_ms == 0 or now_ms < status.full_ms):
		view["left"] = status.left
		view["occupiedBy"] = _or_null(status.occupied_by)
		view["respawnsAt"] = _moment_after(now_ms, status.full_ms)
	return view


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
