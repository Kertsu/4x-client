extends RefCounted
## Where everybody stands on the map of the fake server, by the engine's rules: a base fills a block
## of its own, at the edge of the map for as long as there is room, and never where the pack has put
## something. The engine picks the block by the base's id, and here it is up to chance. To a player
## the two look the same.

const MapDefinition := preload("../pack/map_definition.gd")
const Uuid := preload("../shared/uuid.gd")

## So many rings of blocks are the edge.
const EDGE_RINGS := 2

## For a base that has no place.
const NOWHERE := Vector2i(-1, -1)

var world_id := Uuid.random()

var _map: MapDefinition
## In blocks. What is left over at the right and at the bottom has no room for a base.
var _size: Vector2i
## The blocks that nobody can get any more.
var _taken: Dictionary[Vector2i, bool] = {}
## Blocks in the order in which they are given away. Some may be taken by now.
var _waiting: Array[Vector2i] = []
## Whether those inside are among them. A big map has many, and few games fill its edge.
var _is_inside_open := false


func _init(map: MapDefinition) -> void:
	open(map)


## Goes on with the map of another pack. Whoever stands there stays.
func open(map: MapDefinition) -> void:
	_map = map
	_size = map.size / map.base_size
	for tile: Vector2i in _tiles_of_the_pack():
		var block := tile / map.base_size
		if _has(block):
			_taken[block] = true
	_waiting = _shuffled(_edge())
	_is_inside_open = false


func is_full() -> bool:
	return _taken.size() == _size.x * _size.y


## Gives a base a place on a map that isn't full, and says at which tile it starts.
func take_any() -> Vector2i:
	while true:
		if _waiting.is_empty() and not _is_inside_open:
			_is_inside_open = true
			_waiting = _shuffled([_inside()])
		var block: Vector2i = _waiting.pop_back()
		if block not in _taken:
			return _take(block)

	return NOWHERE


## Gives a base the block that `tile` is in. `NOWHERE` when no base can stand there.
func take_at(tile: Vector2i) -> Vector2i:
	var block := tile / _map.base_size
	var is_free := tile.x >= 0 and tile.y >= 0 and _has(block) and block not in _taken
	return _take(block) if is_free else NOWHERE


func _take(block: Vector2i) -> Vector2i:
	_taken[block] = true
	return block * _map.base_size


func _has(block: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, _size).has_point(block)


## Empty on a map that is too small for an inside.
func _inside() -> Rect2i:
	var size := _size - Vector2i.ONE * 2 * EDGE_RINGS
	return Rect2i(Vector2i.ONE * EDGE_RINGS, size) if size.x > 0 and size.y > 0 else Rect2i()


## The parts of the map around the inside.
func _edge() -> Array[Rect2i]:
	var inside := _inside()
	if not inside.has_area():
		return [Rect2i(Vector2i.ZERO, _size)]

	return [
		Rect2i(0, 0, _size.x, EDGE_RINGS),
		Rect2i(0, inside.end.y, _size.x, EDGE_RINGS),
		Rect2i(0, EDGE_RINGS, EDGE_RINGS, inside.size.y),
		Rect2i(inside.end.x, EDGE_RINGS, EDGE_RINGS, inside.size.y),
	]


func _shuffled(parts: Array[Rect2i]) -> Array[Vector2i]:
	var blocks: Array[Vector2i] = []
	for part: Rect2i in parts:
		for y: int in range(part.position.y, part.end.y):
			for x: int in range(part.position.x, part.end.x):
				blocks.append(Vector2i(x, y))

	blocks.shuffle()
	return blocks


func _tiles_of_the_pack() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for spawn_id: String in _map.spawns:
		tiles.append(_map.spawns[spawn_id].tile)
	for node_id: String in _map.nodes:
		tiles.append(_map.nodes[node_id].tile)
	return tiles
