class_name FourXMap
extends FourXPart
## The map that the player's base stands on: the bases of all players there, hostile armies, and
## places to gather from. It is [member FourXClient.map].
##
## An area is a [Rect2i] in tiles, and the first tile is at (0, 0). Ask for what the camera shows,
## as often as you draw it, and move the camera as you like: what isn't known yet or may be old is
## read in the background, what is nearest to the middle of the area first. Until then you get what
## is known of it. An area can reach over the edge of the map, where there is nothing.
##
## Other players change the map all the time. So while you ask for an area it is read again every
## few seconds, and [signal FourXPart.changed] tells when there is something new. What nobody asks
## for isn't read, and what is far away is forgotten.

const Clock := preload("../time/clock.gd")
const MapGrid := preload("map_grid.gd")
const MapPiece := preload("map_piece.gd")
const MapPieces := preload("map_pieces.gd")
const Pack := preload("../pack/pack.gd")

var _pack: Pack
var _grid: MapGrid
var _pieces: MapPieces


func _init(keeper: PartKeeper, pack: Pack, clock: Clock) -> void:
	super(keeper)
	_pack = pack
	_grid = MapGrid.new(pack.map)
	pack.replaced.connect(_measure)
	_pieces = MapPieces.new(keeper, pack, _grid, clock)


## How many tiles the map has, by the content pack. It is there before signing in, too.
func size() -> Vector2i:
	return _grid.size


## The tiles the player's own base stands on. Without any tiles before signing in. When it changes,
## [signal FourXClient.base_changed] tells.
func home() -> Rect2i:
	var base := _keeper.find_base()
	return base.place if base else Rect2i()


## False until all of [param area] was read once since [method FourXClient.sign_in]. While it is
## false, the other answers about the area can lack something. It is false again for an area that
## was forgotten, because the camera was far away. Without an area it is about [method home].
func is_known(area: Rect2i = Rect2i()) -> bool:
	if not _keeper.find_base():
		return false

	var pieces := _pieces.ask(area if area.has_area() else home())
	return pieces.all(func(piece: Vector2i) -> bool: return _pieces.find(piece) != null)


## Every base with a tile in [param area], the player's own too. Each is there once.
func bases_in(area: Rect2i) -> Array[FourXMapBase]:
	var on_map := _grid.clip(area)
	return _pieces.bases.in_pieces(_pieces.ask(area)).filter(
		func(base: FourXMapBase) -> bool: return base.tiles.intersects(on_map)
	)


## Every place for a hostile army in [param area], also one whose army is beaten and not back yet.
## That one comes back by the clock, so ask again to see it. [signal FourXPart.changed] doesn't
## tell.
func spawns_in(area: Rect2i) -> Array[FourXMapSpawn]:
	var on_map := _grid.clip(area)
	var now_ms := _keeper.now_ms()
	var found: Array[FourXMapSpawn] = []
	for piece: MapPiece in _known_in(area):
		for spawn: FourXMapSpawn in piece.spawns:
			if on_map.has_point(spawn.tile):
				found.append(spawn.seen_at(now_ms))
	return found


## Every place to gather from in [param area], also an empty one. That one fills up again by the
## clock, like an army that comes back in [method spawns_in].
func nodes_in(area: Rect2i) -> Array[FourXMapNode]:
	var on_map := _grid.clip(area)
	var now_ms := _keeper.now_ms()
	var found: Array[FourXMapNode] = []
	for piece: MapPiece in _known_in(area):
		for node: FourXMapNode in piece.nodes:
			if on_map.has_point(node.tile):
				found.append(node.seen_at(now_ms))
	return found


func _measure() -> void:
	_pieces.forget_everything()
	_grid.measure(_pack.map)


func _known_in(area: Rect2i) -> Array[MapPiece]:
	var known: Array[MapPiece] = []
	for piece: Vector2i in _pieces.ask(area):
		var state := _pieces.find(piece)
		if state:
			known.append(state)
	return known
