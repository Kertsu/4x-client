extends RefCounted
## What every player on the fake server shows of themselves, by the engine's rules. The map and the
## profile of a player both come from here.

const Fact := preload("fact.gd")
const FakeAlliance := preload("fake_alliance.gd")
const FakeBase := preload("fake_base.gd")
const Pack := preload("../pack/pack.gd")
const RenameRules := preload("../rename/rename_rules.gd")

const MS_PER_SECOND := 1000

## How the engine names a base: this, and then the start of its id.
const NAME_START := "Base-"
const LONGEST_ID_IN_NAME := 8

## Makes Godot read a pattern as the engine does: capital letters of any script make no difference,
## and `\d` and `\w` are only those of English.
const LIKE_THE_ENGINE := "(*UTF)(?i)"

## What the engine looks at before it looks for banned words.
const BEFORE_BANNED: Array[String] = ["RENAME_NOT_ALLOWED", "INVALID_NAME"]

var _pack: Pack
var _banned: Array[RegEx] = []
## By base id.
var _profiles: Dictionary[String, Profile] = {}


class Profile:
	extends RefCounted
	var name: String
	var avatar: String
	## Empty for none, like the next two.
	var frame := ""
	var motto := ""
	## For a base that is in no alliance, so that a game can show one with a tag anyway.
	var alliance_tag := ""
	## Null for a base in none.
	var alliance: FakeAlliance
	## What was unlocked for them, without what is free for everybody.
	var unlocked_avatars: Array[String] = []
	var unlocked_frames: Array[String] = []
	## When they can have another name.
	var rename_wait_ends_ms := RenameRules.NO_WAIT_MS


func _init(pack: Pack) -> void:
	_pack = pack
	pack.replaced.connect(_ban_names)
	_ban_names()


func _ban_names() -> void:
	_banned.clear()
	for pattern: String in _pack.profile.banned_patterns:
		var banned := RegEx.create_from_string(LIKE_THE_ENGINE + pattern)
		if banned.is_valid():
			_banned.append(banned)
		else:
			push_error("The fake server can't read the banned pattern %s and allows it." % pattern)


## `name` is the engine's own when it is empty.
func add(base_id: String, name: String = "") -> void:
	var profile := Profile.new()
	profile.name = name if name else _first_name_of(base_id)
	profile.avatar = _pack.profile.default_avatar
	_profiles[base_id] = profile


func has(base_id: String) -> bool:
	return base_id in _profiles


## Takes the name and the motto away that a player gave themselves.
func reset(base_id: String) -> void:
	_profiles[base_id].name = _first_name_of(base_id)
	_profiles[base_id].motto = ""


## Puts anything on. What the pack has of it is unlocked from then on.
func dress(
	base_id: String, avatar: String, frame: String, motto: String, alliance_tag: String
) -> void:
	var profile := _profiles[base_id]
	profile.avatar = avatar
	profile.frame = frame
	profile.motto = motto
	profile.alliance_tag = alliance_tag
	profile.unlocked_avatars.append(avatar)
	profile.unlocked_frames.append(frame)


## Whether there is nothing left for `item` to unlock.
func has_all_of(base_id: String, item: FourXItem) -> bool:
	if item.effect != FourXItem.UNLOCK:
		return false

	return item.avatar in _avatars_of(base_id) or item.frame in _frames_of(base_id)


## `alliance` is null for none. Then the base has no tag any more, also none that it was given by
## hand.
func set_alliance(base_id: String, alliance: FakeAlliance) -> void:
	_profiles[base_id].alliance = alliance
	if not alliance:
		_profiles[base_id].alliance_tag = ""


func unlock(base_id: String, item: FourXItem) -> void:
	_profiles[base_id].unlocked_avatars.append(item.avatar)
	_profiles[base_id].unlocked_frames.append(item.frame)


## Changes what `changes` has, by the engine's names, and lets `base` pay for it. Gives the code it
## is refused with, or an empty text. Then nothing has changed.
func change(base: FakeBase, changes: Dictionary, now_ms: int) -> String:
	for field: String in changes:
		var problem := _problem_with(base, field, changes[field], now_ms)
		if problem:
			return problem

	var profile := _profiles[base.id]
	for field: String in changes:
		var value: String = changes[field] if changes[field] else ""
		if field == "name":
			_rename(base, value, now_ms)
		else:
			profile.set(field, value)
	return ""


## With the fields of the engine's answer.
func to_view(base_id: String) -> Dictionary:
	var profile := _profiles[base_id]
	var alliance_tag := profile.alliance.tag if profile.alliance else profile.alliance_tag
	return {
		"baseId": base_id,
		"name": profile.name,
		"avatar": profile.avatar,
		"frame": _or_null(profile.frame),
		"motto": _or_null(profile.motto),
		"allianceTag": _or_null(alliance_tag),
	}


## The part of it that the engine keeps in a report.
func to_report(base_id: String) -> Dictionary:
	var view := to_view(base_id)
	return {"name": view.name, "avatar": view.avatar, "allianceTag": view.allianceTag}


func unlocks_to_view(base_id: String) -> Dictionary:
	return {"avatars": _avatars_of(base_id), "frames": _frames_of(base_id)}


## Whether the pack bans it, for a name of any kind.
func is_banned(text: String) -> bool:
	return _banned.any(func(pattern: RegEx) -> bool: return pattern.search(text) != null)


## Names with the same key count as one.
func key_of(name: String) -> String:
	return RenameRules.trimmed(name).to_lower()


## Empty when there is none.
func _problem_with(base: FakeBase, field: String, value: Variant, now_ms: int) -> String:
	if value == null:
		return ""

	var text: String = value
	match field:
		"name":
			return _problem_with_name(base, text, now_ms)
		"avatar":
			return _problem_with_look(text, _pack.profile.avatars, _avatars_of(base.id))
		"frame":
			return _problem_with_look(text, _pack.profile.frames, _frames_of(base.id))
		_:
			return _problem_with_motto(text)


func _problem_with_name(base: FakeBase, new_name: String, now_ms: int) -> String:
	var profile := _profiles[base.id]
	if RenameRules.is_unchanged(new_name, profile.name):
		return ""

	var missing := RenameRules.missing(
		_pack,
		base.to_state(),
		new_name,
		profile.name,
		profile.rename_wait_ends_ms,
		now_ms,
		base.vip_grants()
	)
	var first := missing[0].reason if not missing.is_empty() else ""
	if first in BEFORE_BANNED:
		return first
	if is_banned(RenameRules.trimmed(new_name)):
		return "NAME_NOT_ALLOWED"
	if first:
		return first
	return "NAME_TAKEN" if _is_taken(new_name, base.id) else ""


func _problem_with_look(id: String, all: Dictionary[String, bool], unlocked: Array) -> String:
	if not id:
		return "BAD_REQUEST"
	if id not in all:
		return "UNKNOWN_COSMETIC"
	return "" if id in unlocked else "COSMETIC_LOCKED"


func _problem_with_motto(words: String) -> String:
	if _pack.profile.longest_motto == _pack.profile.NO_MOTTOS:
		return "MOTTO_NOT_ALLOWED"
	if words.length() > _pack.profile.longest_motto:
		return "INVALID_MOTTO"
	return "NAME_NOT_ALLOWED" if is_banned(words) else ""


func _rename(base: FakeBase, new_name: String, now_ms: int) -> void:
	var profile := _profiles[base.id]
	if RenameRules.is_unchanged(new_name, profile.name):
		return

	var old_name := profile.name
	profile.name = RenameRules.trimmed(new_name)
	profile.rename_wait_ends_ms = now_ms + _pack.profile.rename_wait_seconds * MS_PER_SECOND
	base.pay(_pack.profile.rename_cost, _pack.profile.rename_item_cost, 1)
	base.note(Fact.new("base.renamed", now_ms, {"oldName": old_name, "newName": profile.name}))


## Whether somebody else has it. There is one world here.
func _is_taken(name: String, base_id: String) -> bool:
	return _profiles.keys().any(
		func(other_id: String) -> bool:
			return other_id != base_id and key_of(_profiles[other_id].name) == key_of(name)
	)


## With less of the id when the pack bans the rest or has no room for it.
func _first_name_of(base_id: String) -> String:
	var length := mini(LONGEST_ID_IN_NAME, _pack.profile.longest_name - NAME_START.length())
	while length > 1 and is_banned(NAME_START + base_id.left(length)):
		length -= 1
	return NAME_START + base_id.left(length)


## In the pack's order, like the engine.
func _avatars_of(base_id: String) -> Array[String]:
	var all := _pack.profile.avatars
	var unlocked := _profiles[base_id].unlocked_avatars
	return all.keys().filter(func(id: String) -> bool: return all[id] or id in unlocked)


func _frames_of(base_id: String) -> Array[String]:
	var all := _pack.profile.frames
	var unlocked := _profiles[base_id].unlocked_frames
	return all.keys().filter(func(id: String) -> bool: return all[id] or id in unlocked)


## The engine has null for what isn't there.
func _or_null(text: String) -> Variant:
	if text:
		return text
	return null
