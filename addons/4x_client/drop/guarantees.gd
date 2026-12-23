extends RefCounted
## Keeps the counts towards the guarantees true, for the part and for the client, which opens items.
##
## Nothing is read before somebody asks. From then on every opening reads them again before it gives
## its result, because it changes them, and its answer doesn't say how.

const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const RollCounts := preload("roll_counts.gd")

const PATH := "drops"

var _keeper: PartKeeper
## Null until somebody asks.
var _kept: KeptAnswer


func _init(keeper: PartKeeper) -> void:
	_keeper = keeper
	keeper.stopped.connect(_forget)


## Null until the server has said them. Only for a player who is signed in.
func ask() -> RollCounts:
	if not _kept:
		_kept = _keeper.keep(PATH, RollCounts.of)
	return _kept.ask()


## Waits for the counts after something was opened.
func catch_up() -> void:
	if _kept:
		await _keeper.renew(_kept)


## Something may have been opened, and nobody knows.
func outdate() -> void:
	if _kept:
		_kept.outdate()


func _forget() -> void:
	if _kept:
		_keeper.let_go(_kept)
	_kept = null
