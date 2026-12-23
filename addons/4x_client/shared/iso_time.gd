extends RefCounted
## Moments as the engine writes them, `2026-01-31T12:00:00.000Z`, to and from Unix milliseconds.

const PATTERN := "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}\\.\\d{3}Z$"
const MS_PER_SECOND := 1000
const SECONDS_PER_MINUTE := 60
const MINUTES_PER_HOUR := 60

## A content pack may leave the fraction out, and name another offset than UTC.
const PACK_PATTERN := (
	"^(\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2})(?:\\.(\\d+))?" + "(?:Z|([+-])(\\d{2}):(\\d{2}))$"
)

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


static func is_valid_in_pack(text: String) -> bool:
	return RegEx.create_from_string(PACK_PATTERN).search(text) != null


## A moment as a content pack writes it, such as `2026-01-31T14:00:00+02:00`.
static func pack_to_unix_ms(text: String) -> int:
	var parts := RegEx.create_from_string(PACK_PATTERN).search(text)
	var in_utc := "%s.%sZ" % [parts.get_string(1), parts.get_string(2).rpad(MS_LENGTH, "0")]
	var minutes := parts.get_string(4).to_int() * MINUTES_PER_HOUR + parts.get_string(5).to_int()
	var offset_ms := minutes * SECONDS_PER_MINUTE * MS_PER_SECOND
	return to_unix_ms(in_utc) + (offset_ms if parts.get_string(3) == "-" else -offset_ms)
