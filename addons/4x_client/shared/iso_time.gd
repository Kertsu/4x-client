extends RefCounted
## Moments as the engine writes them, `2026-01-31T12:00:00.000Z`, to and from Unix milliseconds.

const PATTERN := "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}\\.\\d{3}Z$"
const MS_PER_SECOND := 1000

## Where the milliseconds start in the text.
const MS_POSITION := 20
const MS_LENGTH := 3


static func is_valid(text: String) -> bool:
	return RegEx.create_from_string(PATTERN).search(text) != null


static func to_unix_ms(text: String) -> int:
	# Godot reads the seconds and leaves the rest out.
	var seconds := Time.get_unix_time_from_datetime_string(text)
	return seconds * MS_PER_SECOND + text.substr(MS_POSITION, MS_LENGTH).to_int()


static func from_unix_ms(unix_ms: int) -> String:
	var seconds := Time.get_datetime_string_from_unix_time(unix_ms / MS_PER_SECOND)
	return "%s.%03dZ" % [seconds, unix_ms % MS_PER_SECOND]
