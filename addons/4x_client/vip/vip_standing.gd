extends RefCounted
## Where the player stands on the VIP ladder, for the part and for others whose rules ask for it.
##
## It is read once after signing in, and after every order that can give points, whether or not
## somebody asks: a level that was reached is told at once, and that takes knowing the one before
## it. A new day alone reads nothing, unless somebody asks about the daily reward. A game whose pack
## has no VIP never reads.

## The level went up since the last answer. It comes after the news that there is a newer one.
signal level_reached(level: int)
## The server has said where the player stands, also when nothing about it is new.
signal answered

const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Pack := preload("../pack/pack.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const VipStatus := preload("vip_status.gd")

const PATH := "vip"

const UNKNOWN_LEVEL := -1

var _keeper: PartKeeper
var _pack: Pack
## Null for a game without VIP.
var _kept: KeptAnswer
## As the last answer had it.
var _last_level := UNKNOWN_LEVEL


func _init(keeper: PartKeeper, pack: Pack) -> void:
	_keeper = keeper
	_pack = pack
	keeper.stopped.connect(_forget)
	pack.replaced.connect(_follow_pack)
	_follow_pack()


## Null until the server has said it, and for a game without VIP.
func find_status() -> VipStatus:
	return _kept.ask() if _kept else null


## Whether nothing about the level is left to read, also after an order that can have raised it.
## True for a game without VIP.
func is_up_to_date() -> bool:
	return not _kept or (find_status() != null and not _kept.is_outdated())


## 0 as long as nobody knows it.
func level() -> int:
	var status := find_status()
	return status.level if status else 0


## Whether today's reward was claimed. False as long as nobody knows it. This is the one question
## that makes a new day read it again.
func is_daily_claimed() -> bool:
	var status := find_status()
	if not status:
		return false

	_kept.ask_until(status.daily_old_from_ms)
	return status.is_daily_claimed


## What VIP lets the base do more of. Until the server has said it, that is what every level could
## give.
func grants() -> Array[Dictionary]:
	var status := find_status()
	if status:
		return [status.grants]
	return _pack.vip.grants()


## Reads it for a player who has just come in, before any order of theirs can change it.
func read_first() -> void:
	if _kept:
		_kept.reader.goes_first = true
		_kept.read_again()


## Reads it although nobody asks. It leaves a moment later, so an order that gave points has given
## its result by then, also on a server inside the game.
func read_again() -> void:
	if _kept:
		_kept.outdate()
		_kept.ask()


## Reads nothing for a pack without VIP.
func _follow_pack() -> void:
	var has_vip := not _pack.vip.levels.is_empty()
	if has_vip and not _kept:
		_kept = _keeper.keep(PATH, _to_status)
		_kept.changed.connect(_compare_levels)
	elif _kept and not has_vip:
		_keeper.let_go(_kept)
		_kept = null


func _to_status(answer: JsonRecord, at_ms: int) -> VipStatus:
	return VipStatus.of(answer, at_ms, _pack.day_starts_at_hour)


func _compare_levels() -> void:
	var status: VipStatus = _kept.find_state()
	# A game that hears of the answer can have signed the player out by now.
	if not status:
		return

	var level_before := _last_level
	_last_level = status.level
	answered.emit()
	if level_before != UNKNOWN_LEVEL and status.level > level_before:
		level_reached.emit(status.level)


func _forget() -> void:
	_last_level = UNKNOWN_LEVEL
