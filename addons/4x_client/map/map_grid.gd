extends RefCounted
## Cuts the map into square pieces, each small enough for one request. A piece is named by its
## column and row. Those at the right and at the bottom are smaller when the map ends there.

const MapDefinition := preload("../pack/map_definition.gd")

## A piece has no more tiles than this on a side, also when the server would show more. So a phone's
## screen touches a few pieces, and an answer stays small where bases stand side by side.
const LONGEST_SIDE := 40

## Of the map, in tiles.
var size: Vector2i
## Of a piece, in tiles.
var side := LONGEST_SIDE


func _init(map: MapDefinition) -> void:
	measure(map)


## Cuts another map, for a pack that was replaced. No piece from before may be in use any more.
func measure(map: MapDefinition) -> void:
	size = map.size
	side = LONGEST_SIDE
	if map.most_tiles_at_once != MapDefinition.NO_LIMIT:
		side = mini(LONGEST_SIDE, floori(sqrt(map.most_tiles_at_once)))


## The part of `area` that is on the map. Without any tiles when all of it is outside.
func clip(area: Rect2i) -> Rect2i:
	# A number on its own has room for more than one in a Rect2i, so nothing overflows here.
	var left := maxi(0, area.position.x)
	var top := maxi(0, area.position.y)
	var right := mini(size.x, area.position.x + area.size.x)
	var bottom := mini(size.y, area.position.y + area.size.y)
	if right <= left or bottom <= top:
		return Rect2i()

	return Rect2i(left, top, right - left, bottom - top)


## The pieces that have a tile of `area`.
func pieces_in(area: Rect2i) -> Array[Vector2i]:
	var pieces: Array[Vector2i] = []
	var tiles := clip(area)
	if not tiles.has_area():
		return pieces

	var first := tiles.position / side
	var last := (tiles.end - Vector2i.ONE) / side
	for y: int in range(first.y, last.y + 1):
		for x: int in range(first.x, last.x + 1):
			pieces.append(Vector2i(x, y))
	return pieces


## The tiles of a piece.
func tiles_of(piece: Vector2i) -> Rect2i:
	return clip(Rect2i(piece * side, Vector2i.ONE * side))


## How far a piece is from a place on the map, for putting pieces in order. The one that the place
## is in is the nearest.
func distance(piece: Vector2i, place: Vector2) -> float:
	var middle := (Vector2(piece) + Vector2.ONE / 2.0) * side
	return middle.distance_squared_to(place)
