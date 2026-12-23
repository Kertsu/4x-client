extends RefCounted
## Finds out what marches have done since the last base, and gives each thing once.
##
## A march stays in the base for a while after it came home, so that it is gone says nothing. What
## counts is how far it got.

const BaseState := preload("base_state.gd")

const ARRIVED := 1
const LEFT_NODE := 2
const CAME_HOME := 3

## How far each march in the last base got, by its id.
var _known: Dictionary[String, int] = {}


## Something that a march did.
class Move:
	extends RefCounted
	var march: FourXMarch
	## `ARRIVED`, `LEFT_NODE` or `CAME_HOME`.
	var reached: int
	var at_ms: int

	func _init(moved: FourXMarch, how_far: int, moved_ms: int) -> void:
		march = moved
		reached = how_far
		at_ms = moved_ms


## What happened up to `newer`, the base that came after `older`. What the first base has is no
## news, because the player wasn't there yet.
func between(older: BaseState, newer: BaseState) -> Array[Move]:
	var moves: Array[Move] = []
	var known: Dictionary[String, int] = {}
	for march: FourXMarch in newer.marches():
		var reached := 0
		if march.phase == FourXMarch.HOME:
			reached = CAME_HOME
		elif march.outcome == FourXMarch.GATHERED:
			reached = LEFT_NODE
		elif march.has_arrived():
			reached = ARRIVED
		# Another server can be a little behind, and not know of something yet that was told.
		var before: int = _known.get(march.id, 0)
		known[march.id] = maxi(before, reached)
		var has_gathered := march.outcome == FourXMarch.GATHERED
		moves.append_array(_moves_of(march, before, reached, has_gathered))

	# A new march lets the server forget the oldest that came home, maybe before the client could read
	# how that one went.
	for march: FourXMarch in older.marches():
		if not newer.find_march(march.id):
			var has_gathered := march.phase == FourXMarch.GATHERING
			march.phase = FourXMarch.HOME
			moves.append_array(_moves_of(march, _known[march.id], CAME_HOME, has_gathered))

	_known = known
	if not older.id:
		moves.clear()
	return moves


## `has_gathered` is false for a march that found its node empty or taken, and for one to an army.
func _moves_of(march: FourXMarch, before: int, reached: int, has_gathered: bool) -> Array[Move]:
	var moves: Array[Move] = []
	# One that was called back never arrives.
	if before < ARRIVED and reached >= ARRIVED and march.outcome != FourXMarch.RECALLED:
		moves.append(Move.new(march, ARRIVED, march.arrives_ms))
	if has_gathered and before < LEFT_NODE and reached >= LEFT_NODE:
		moves.append(Move.new(march, LEFT_NODE, march.leaves_ms))
	if before < CAME_HOME and reached >= CAME_HOME:
		moves.append(Move.new(march, CAME_HOME, march.returns_ms))
	return moves
