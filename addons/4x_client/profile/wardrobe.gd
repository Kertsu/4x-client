extends RefCounted
## The pictures and frames the player can put on.
##
## What is free for everybody is in the pack, and the server says the rest when somebody asks.

const KeptAnswer := preload("../part/kept_answer.gd")
const Pack := preload("../pack/pack.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const Unlocks := preload("unlocks.gd")

const PATH := "profile/unlocks"

var _pack: Pack
var _kept: KeptAnswer


func _init(keeper: PartKeeper, pack: Pack) -> void:
	_pack = pack
	_kept = keeper.keep(PATH, Unlocks.of)


func has_avatar(avatar_id: String) -> bool:
	return _pack.profile.avatars.get(avatar_id, false) or avatar_id in _unlocks().avatar_ids


func has_frame(frame_id: String) -> bool:
	return _pack.profile.frames.get(frame_id, false) or frame_id in _unlocks().frame_ids


func _unlocks() -> Unlocks:
	var known: Unlocks = _kept.ask()
	return known if known else Unlocks.new()
