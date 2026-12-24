extends RefCounted
## The pieces of the map that are known, and which of them to read.
##
## It reads one at a time, and picks the next only when the one before it is in. So nothing queues
## up behind a camera that moves: what nobody has asked for lately isn't read any more, except for
## the one that is under way.

const Answer := preload("../connection/answer.gd")
const BaseState := preload("../base/base_state.gd")
const Clock := preload("../time/clock.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const MapBases := preload("map_bases.gd")
const MapGrid := preload("map_grid.gd")
const MapPiece := preload("map_piece.gd")
const Pack := preload("../pack/pack.gd")
const PartKeeper := preload("../part/part_keeper.gd")

const PATH := "/map?worldId=%s&x=%d&y=%d&width=%d&height=%d"

const MS_PER_SECOND := 1000.0

## A screen asks a few times a second, and maybe not for everything in one question. What was asked
## for within this time is on it.
const ON_SCREEN_MS := 1000

## The questions of one screen come within this time. What only an older one asked for may be where
## the camera was before.
const SAME_SCREEN_MS := 50

## The engine lets a player read 20 times a second, and past that it makes everything wait, orders
## too. So the map leaves most of that to the others, however near the server is.
const MS_BETWEEN_READS := 100

## How long one piece is tried. After that it is the turn of what is on the screen by then.
const PATIENCE_SECONDS := 5.0

## Pieces that are kept although nobody asks for them, for a camera that comes back.
const MOST_SPARE := 32

## What stands in the known pieces.
var bases: MapBases

var _keeper: PartKeeper
var _pack: Pack
var _clock: Clock
var _grid: MapGrid

## The world whose map this is. Empty while nothing is known.
var _world_id := ""
var _kept: Dictionary[Vector2i, KeptAnswer] = {}
## When a piece last couldn't be read, in ticks.
var _failed_ms: Dictionary[Vector2i, int] = {}
## When each piece was last asked for, in ticks. It has only those of the last seconds.
var _asked_ms: Dictionary[Vector2i, int] = {}
var _cleaned_ms := 0
## When the last question came, in ticks.
var _newest_ms := 0
## How far each of those is from the middle of the question that asked for it last.
var _distances: Dictionary[Vector2i, float] = {}
## The middle of the last question, in tiles.
var _middle := Vector2.ZERO

## How often each march of the player has changed what is at its target, by its id. Every change up
## to here was dealt with.
var _changes: Dictionary[String, int] = {}

## The piece that was read last. Its read may still be under way.
var _last_read: KeptAnswer
## The next read leaves at this moment or later, in ticks.
var _earliest_read_ms := 0
## For the next read.
var _alarm: Clock.Alarm


func _init(keeper: PartKeeper, pack: Pack, grid: MapGrid, clock: Clock) -> void:
	_keeper = keeper
	_pack = pack
	_grid = grid
	_clock = clock
	bases = MapBases.new(grid)
	keeper.stopped.connect(forget_everything)


## The pieces that `area` touches. Those that may be old are read, for as long as somebody asks for
## them.
func ask(area: Rect2i) -> Array[Vector2i]:
	var base := _keeper.find_base()
	if not base:
		return []
	if base.map_world_id != _world_id:
		forget_everything()
		_world_id = base.map_world_id

	var pieces := _grid.pieces_in(area)
	if pieces.is_empty():
		return pieces

	_outdate_targets(base)
	_middle = Vector2(area.position) + Vector2(area.size) / 2.0
	var now_ms := _clock.ticks_ms()
	_newest_ms = now_ms
	var is_any_due := false
	for piece: Vector2i in pieces:
		_asked_ms[piece] = now_ms
		_distances[piece] = _grid.distance(piece, _middle)
		is_any_due = is_any_due or _is_due(piece)
	if now_ms - _cleaned_ms >= ON_SCREEN_MS:
		_forget_old_questions()
	if is_any_due and not _is_reading():
		_read_soon()
	return pieces


## Null for a piece that nobody has read yet.
func find(piece: Vector2i) -> MapPiece:
	return _kept[piece].find_state() if piece in _kept else null


## A march of the player that arrived has changed what is there, and one that gathered has done so
## again when it left. Everything else is still true. It goes by what the server says, because one
## that is a little behind would still show the old army.
func _outdate_targets(base: BaseState) -> void:
	for march: FourXMarch in base.marches():
		var changes := int(march.has_arrived()) + int(march.outcome == FourXMarch.GATHERED)
		if changes <= _changes.get(march.id, 0):
			continue
		for id: String in _changes.keys():
			if not base.find_march(id):
				_changes.erase(id)
		_changes[march.id] = changes

		var piece := march.tile / _grid.side
		if piece in _kept:
			_kept[piece].outdate()


func _is_due(piece: Vector2i) -> bool:
	return piece not in _kept or _kept[piece].is_due()


## Not right now: the game may be halfway through its questions, and what it shows must not change
## under it.
func _read_soon() -> void:
	if not _alarm:
		var wait_ms := maxi(0, _earliest_read_ms - _clock.ticks_ms())
		_alarm = _clock.alarm_in(wait_ms / MS_PER_SECOND)
		_alarm.rang.connect(_read_next)


func _is_reading() -> bool:
	return _last_read != null and _last_read.reader.is_reading()


func _read_next() -> void:
	_alarm = null
	if _is_reading():
		return

	var is_found := false
	var next := Vector2i.ZERO
	for piece: Vector2i in _asked_ms:
		if _is_due(piece) and (not is_found or _goes_before(piece, next)):
			is_found = true
			next = piece
	if is_found:
		_read(next)


## What nobody has seen yet comes first, and then what is nearest to where the player looks. What
## the camera has left behind has to wait for that, and so has a piece that couldn't be read.
func _goes_before(piece: Vector2i, other: Vector2i) -> bool:
	var failed_ms: int = _failed_ms.get(piece, 0)
	var other_failed_ms: int = _failed_ms.get(other, 0)
	if failed_ms != other_failed_ms:
		return failed_ms < other_failed_ms

	var is_left_behind := _is_left_behind(piece)
	if is_left_behind != _is_left_behind(other):
		return not is_left_behind

	var is_new := find(piece) == null
	if is_new != (find(other) == null):
		return is_new

	return _distances[piece] < _distances[other]


func _is_left_behind(piece: Vector2i) -> bool:
	return _newest_ms - _asked_ms[piece] > SAME_SCREEN_MS


func _read(piece: Vector2i) -> void:
	if piece not in _kept:
		_add(piece)
	_last_read = _kept[piece]
	_earliest_read_ms = _clock.ticks_ms() + MS_BETWEEN_READS
	_last_read.read_again()


func _add(piece: Vector2i) -> void:
	var tiles := _grid.tiles_of(piece)
	var path := PATH % [_world_id, tiles.position.x, tiles.position.y, tiles.size.x, tiles.size.y]
	var kept := _keeper.keep(path, MapPiece.of.bind(_pack, _keeper.find_base().id))
	kept.taken.connect(_take.bind(piece))
	kept.reader.patience_seconds = PATIENCE_SECONDS
	kept.reader.answered.connect(_on_answered.bind(piece))
	_kept[piece] = kept


func _take(state: MapPiece, piece: Vector2i) -> void:
	bases.take(piece, state.bases)
	if _has_a_march_lost_its_node(state):
		_keeper.read_base_again()


## Whether somebody else, or nobody, is at a node where the base in hand still has a march that
## gathers. This answer is newer than that base, and what came of the march is only in the next one.
func _has_a_march_lost_its_node(state: MapPiece) -> bool:
	var base := _keeper.find_base()
	for march: FourXMarch in base.marches():
		if march.phase != FourXMarch.GATHERING:
			continue
		for node: FourXMapNode in state.nodes:
			if node.id == march.node_id and node.occupied_by != base.id:
				return true
	return false


func _on_answered(answer: Answer, piece: Vector2i) -> void:
	if answer.is_ok():
		_failed_ms.erase(piece)
	else:
		_failed_ms[piece] = _clock.ticks_ms()
	_forget_spare_pieces()
	_read_soon()


func _forget_old_questions() -> void:
	_cleaned_ms = _clock.ticks_ms()
	for piece: Vector2i in _asked_ms.keys():
		if _cleaned_ms - _asked_ms[piece] > ON_SCREEN_MS:
			_asked_ms.erase(piece)
			_distances.erase(piece)


## Those that nobody could read go, and then those that are far away.
func _forget_spare_pieces() -> void:
	_forget_old_questions()
	var spare: Array[Vector2i] = []
	for piece: Vector2i in _kept.keys():
		if piece in _asked_ms:
			continue
		if find(piece):
			spare.append(piece)
		else:
			_forget(piece)
	if spare.size() <= MOST_SPARE:
		return

	spare.sort_custom(
		func(left: Vector2i, right: Vector2i) -> bool:
			return _grid.distance(left, _middle) < _grid.distance(right, _middle)
	)
	for piece: Vector2i in spare.slice(MOST_SPARE):
		_forget(piece)


func _forget(piece: Vector2i) -> void:
	bases.forget(piece)
	_keeper.let_go(_kept[piece])
	_kept.erase(piece)
	_failed_ms.erase(piece)


## Also for a map that is cut into other pieces from here on.
func forget_everything() -> void:
	for piece: Vector2i in _kept.keys():
		_forget(piece)
	_asked_ms.clear()
	_distances.clear()
	_world_id = ""
	_alarm = null
