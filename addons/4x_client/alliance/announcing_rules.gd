extends RefCounted
## When a member can write to the whole alliance, as the engine's `createAllianceAnnouncement`
## decides it. These numbers are the engine's own, so no pack has them.

const RenameRules := preload("../rename/rename_rules.gd")

const LONGEST_TEXT := 500
## How long an alliance waits after each announcement, whoever wrote it.
const INTERVAL_MS := 60_000
## The server forgets all but the newest.
const MOST_KEPT := 50

## For an alliance in which nobody has written yet.
const NEVER_MS := -INTERVAL_MS

const MS_PER_SECOND := 1000.0


## Everything that keeps a member from writing this. The first entry has the code the server would
## refuse it with. `newest_ms` is when the last one was written. The server also refuses a NUL,
## which no text of Godot can have.
static func missing(
	is_permitted: bool, text: String, newest_ms: int, now_ms: int
) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if not is_permitted:
		entries.append(FourXMissing.new("NOT_PERMITTED"))
	# Unlike in a description, an emoji is one character here, as Godot counts too.
	var length := trimmed(text).length()
	if length == 0:
		entries.append(FourXMissing.new("INVALID_ANNOUNCEMENT_TEXT"))
	if length > LONGEST_TEXT:
		entries.append(FourXMissing.new("ANNOUNCEMENT_TOO_LONG", "", length, LONGEST_TEXT))
	var wait_ms := newest_ms + INTERVAL_MS - now_ms
	if wait_ms > 0:
		var seconds := ceili(wait_ms / MS_PER_SECOND)
		entries.append(FourXMissing.new("ANNOUNCEMENT_RATE_LIMITED", "", seconds))
	return entries


## What the server keeps of a text.
static func trimmed(text: String) -> String:
	return RenameRules.trimmed(text)
