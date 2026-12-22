extends RefCounted
## Every base in the pieces that are known, each at one place.
##
## A base stands in every piece it touches, and those are read one after the other. When it moved or
## went away in between, they contradict each other. The piece that was read last is right: what it
## doesn't have is gone, also from the pieces beside it, and what it has isn't anywhere else.

const MapGrid := preload("map_grid.gd")

var _grid: MapGrid
var _bases: Dictionary[String, FourXMapBase] = {}
## The ids of the bases that touch each known piece.
var _ids: Dictionary[Vector2i, Dictionary] = {}


func _init(grid: MapGrid) -> void:
	_grid = grid


## Takes in all the bases of a piece that has just been read.
func take(piece: Vector2i, bases: Array[FourXMapBase]) -> void:
	if piece not in _ids:
		_ids[piece] = _ids_touching(piece)
	for id: String in _ids[piece].keys():
		_remove(id)

	for base: FourXMapBase in bases:
		_remove(base.id)
		_bases[base.id] = base
		for touched: Vector2i in _known_pieces_of(base):
			_ids[touched][base.id] = true


func forget(piece: Vector2i) -> void:
	var before: Dictionary = _ids.get(piece, {})
	_ids.erase(piece)
	for id: String in before:
		if _known_pieces_of(_bases[id]).is_empty():
			_bases.erase(id)


## The bases that touch any of `pieces`, each once.
func in_pieces(pieces: Array[Vector2i]) -> Array[FourXMapBase]:
	var ids := {}
	for piece: Vector2i in pieces:
		var in_piece: Dictionary = _ids.get(piece, {})
		ids.merge(in_piece)

	var found: Array[FourXMapBase] = []
	for id: String in ids:
		found.append(_bases[id])
	return found


func _remove(id: String) -> void:
	if id not in _bases:
		return

	for touched: Vector2i in _known_pieces_of(_bases[id]):
		_ids[touched].erase(id)
	_bases.erase(id)


## The bases that stick into a piece from those beside it.
func _ids_touching(piece: Vector2i) -> Dictionary:
	var tiles := _grid.tiles_of(piece)
	var ids := {}
	for id: String in _bases:
		if _bases[id].tiles.intersects(tiles):
			ids[id] = true
	return ids


func _known_pieces_of(base: FourXMapBase) -> Array[Vector2i]:
	return _grid.pieces_in(base.tiles).filter(func(piece: Vector2i) -> bool: return piece in _ids)
