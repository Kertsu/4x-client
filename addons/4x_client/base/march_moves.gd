extends RefCounted
## Finds out what marches have done since the last base, and gives each thing once.
##
## A march stays in the base for a while after it came home, so that it is gone says nothing. What
## counts is how far it got.

const BaseState := preload("base_state.gd")

const ARRIVED := 1
const CAME_HOME := 2

## How far each march in the last base got, by its id.
var _known: Dictionary[String, int] = {}


## Something that a march did.
class Move:
	extends RefCounted
	var march: FourXMarch
	var at_ms: int
	## Whether it came home. If not, it reached its target.
	var is_home: bool

	func _init(moved: FourXMarch, came_home: bool) -> void:
		march = moved
		is_home = came_home
		at_ms = moved.returns_ms if came_home else moved.arrives_ms


## What happened up to `newer`, the base that came after `older`. What the first base has is no
## news, because the player wasn't there yet.
func between(older: BaseState, newer: BaseState) -> Array[Move]:
	var moves: Array[Move] = []
	var known: Dictionary[String, int] = {}
	for march: FourXMarch in newer.marches():
		var reached := 0
		if march.phase == FourXMarch.HOME:
			reached = CAME_HOME
		elif march.has_arrived():
			reached = ARRIVED
		# Another server can be a little behind, and not know of something yet that was told.
		var before: int = _known.get(march.id, 0)
		known[march.id] = maxi(before, reached)
		moves.append_array(_moves_of(march, before, reached))

	# A new march lets the server forget the oldest that came home, maybe before the client could read
	# how that one went.
	for march: FourXMarch in older.marches():
		if not newer.find_march(march.id):
			march.phase = FourXMarch.HOME
			moves.append_array(_moves_of(march, _known[march.id], CAME_HOME))

	_known = known
	if not older.id:
		moves.clear()
	return moves


func _moves_of(march: FourXMarch, before: int, reached: int) -> Array[Move]:
	var moves: Array[Move] = []
	# One that was called back never arrives.
	if before < ARRIVED and reached >= ARRIVED and march.outcome != FourXMarch.RECALLED:
		moves.append(Move.new(march, false))
	if before < CAME_HOME and reached >= CAME_HOME:
		moves.append(Move.new(march, true))
	return moves
