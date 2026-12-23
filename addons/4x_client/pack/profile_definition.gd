extends RefCounted
## What players can show of themselves by the content pack, and what a new name takes.

const JsonRecord := preload("../shared/json_record.gd")

## The one that the engine has for a pack without a profile.
const DEFAULT_AVATAR := {"id": "default", "default": true}
const DEFAULT_SHORTEST_NAME := 3
const DEFAULT_LONGEST_NAME := 16
## The longest motto of a pack that has none.
const NO_MOTTOS := 0

## By id, in the pack's order: whether it is free for everybody. The others have to be unlocked.
var avatars: Dictionary[String, bool] = {}
var frames: Dictionary[String, bool] = {}
## What everybody looks like who hasn't chosen anything else.
var default_avatar := ""

## In letters.
var shortest_name: int
var longest_name: int
var longest_motto: int
## What no name and no motto may have in it, as JavaScript writes regular expressions.
var banned_patterns: Array[String] = []

var rename_cost: Dictionary[String, float]
var rename_item_cost: Dictionary[String, int]
## From one new name to the next.
var rename_wait_seconds: int


func _init(entry: JsonRecord) -> void:
	avatars = _by_id(entry.records("avatars", [DEFAULT_AVATAR]))
	frames = _by_id(entry.records("frames", []))
	for avatar_id: String in avatars:
		if not default_avatar and avatars[avatar_id]:
			default_avatar = avatar_id

	shortest_name = entry.whole_number("nameMinLength", DEFAULT_SHORTEST_NAME)
	longest_name = entry.whole_number("nameMaxLength", DEFAULT_LONGEST_NAME)
	longest_motto = entry.whole_number("mottoMaxLength", NO_MOTTOS)
	banned_patterns.assign(entry.list("bannedNamePatterns", []).map(str))

	var cost := entry.record("renameCost", {})
	rename_cost = cost.numbers("resources", {})
	rename_item_cost = cost.whole_numbers("items", {})
	rename_wait_seconds = entry.whole_number("renameCooldownSeconds", 0)


func _by_id(entries: Array[JsonRecord]) -> Dictionary[String, bool]:
	var found: Dictionary[String, bool] = {}
	for entry: JsonRecord in entries:
		found[entry.text("id")] = entry.flag("default", false)
	return found
