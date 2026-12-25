extends RefCounted
## When a base can post in a chat, as the engine's `ChatService` decides it.

const BaseState := preload("../base/base_state.gd")
const ChatSettings := preload("../pack/chat_settings.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
const RenameRules := preload("../rename/rename_rules.gd")

const MS_PER_SECOND := 1000

## For a base that hasn't posted yet. Far enough back for any wait.
const NEVER_MS := -9_007_199_254_740_992

## Nothing but white space, what is never drawn, and what controls or formats the rest.
const SHOWS_NOTHING := "^[\\p{White_Space}\\p{Default_Ignorable_Code_Point}\\p{Cc}\\p{Cf}]*$"


## Everything that keeps the base from posting this. The first entry has the code the server would
## refuse it with. `settings` is null for a chat that is closed. `last_post_ms` is when the base
## posted there last. The server also refuses a NUL and half of a surrogate pair, which no text of
## Godot can have.
static func missing(
	pack: Pack,
	settings: ChatSettings,
	base: BaseState,
	text: String,
	is_member: bool,
	last_post_ms: int,
	vip_level: int,
	now_ms: int
) -> Array[FourXMissing]:
	if not settings:
		return [FourXMissing.new("NOT_ENABLED")]

	var entries: Array[FourXMissing] = []
	var fault := fault_of(settings, text)
	if fault:
		entries.append(fault)
	if not is_member:
		entries.append(FourXMissing.new("NOT_IN_ALLIANCE"))
	entries.append_array(
		OrderRules.unmet_as("CHAT_REQUIREMENTS_NOT_MET", pack, base, settings.requires, now_ms)
	)
	if settings.vip_level > vip_level:
		entries.append(FourXMissing.new("CHAT_REQUIREMENTS_NOT_MET", "", settings.vip_level))
	var left_ms := wait_ms(settings, last_post_ms, now_ms)
	if left_ms > 0:
		var seconds := ceili(float(left_ms) / MS_PER_SECOND)
		entries.append(FourXMissing.new("CHAT_RATE_LIMITED", "", seconds))
	return entries


## How long the base still waits. Like on the engine, a last post that a wrong clock has put far
## ahead doesn't count.
static func wait_ms(settings: ChatSettings, last_post_ms: int, now_ms: int) -> int:
	var interval_ms := settings.interval_seconds * MS_PER_SECOND
	if absi(now_ms - last_post_ms) >= interval_ms:
		return 0
	return last_post_ms + interval_ms - now_ms


## What the server keeps of a text.
static func trimmed(text: String) -> String:
	return RenameRules.trimmed(text)


## What is wrong with the text itself. Null for a good one.
static func fault_of(settings: ChatSettings, text: String) -> FourXMissing:
	# An emoji is one character here, as Godot counts too.
	var length := trimmed(text).length()
	if length > settings.longest_text:
		return FourXMissing.new("CHAT_TEXT_TOO_LONG", "", length, settings.longest_text)
	if RegEx.create_from_string(SHOWS_NOTHING).search(trimmed(text)):
		return FourXMissing.new("INVALID_CHAT_TEXT")
	return null
