extends RefCounted
## The pictures and frames the player can put on.
##
## What is free for everybody is in the pack, and the server says the rest when somebody asks. An
## item names what it unlocks, and that is for good. So after one was used nothing has to be read,
## and other orders on the base don't make anything old here.

const KeptAnswer := preload("../part/kept_answer.gd")
const Pack := preload("../pack/pack.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const Unlocks := preload("unlocks.gd")

const PATH := "profile/unlocks"

var _keeper: PartKeeper
var _pack: Pack
var _kept: KeptAnswer
## What items have unlocked since signing in.
var _new_avatar_ids: Array[String] = []
var _new_frame_ids: Array[String] = []


func _init(keeper: PartKeeper, pack: Pack) -> void:
	_keeper = keeper
	_pack = pack
	_kept = keeper.keep(PATH, Unlocks.of)
	_kept.follows_pack = false
	keeper.stopped.connect(_forget)


func has_avatar(avatar_id: String) -> bool:
	return (
		_pack.profile.avatars.get(avatar_id, false)
		or avatar_id in _new_avatar_ids
		or avatar_id in _unlocks().avatar_ids
	)


func has_frame(frame_id: String) -> bool:
	return (
		_pack.profile.frames.get(frame_id, false)
		or frame_id in _new_frame_ids
		or frame_id in _unlocks().frame_ids
	)


## Whether there is nothing left for `item` to unlock. False for an item that unlocks nothing, and
## as long as the server hasn't said it.
func has_all_of(item: FourXItem) -> bool:
	if item.effect != FourXItem.UNLOCK:
		return false

	return has_avatar(item.avatar) if item.avatar else has_frame(item.frame)


## Takes in how using `item` went. Without a clear yes from the server it may have worked, or
## something here is wrong.
func note_use(item: FourXItem, result: FourXResult) -> void:
	if not result.ok:
		_keeper.outdate()
		return

	if item.avatar:
		_new_avatar_ids.append(item.avatar)
	else:
		_new_frame_ids.append(item.frame)
	_keeper.changed.emit()


func _unlocks() -> Unlocks:
	var known: Unlocks = _kept.ask()
	return known if known else Unlocks.new()


func _forget() -> void:
	_new_avatar_ids.clear()
	_new_frame_ids.clear()
