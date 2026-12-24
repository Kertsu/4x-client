extends GutTest

const AnnouncingRules := preload("res://addons/4x_client/alliance/announcing_rules.gd")

const NOW_MS := 1_800_000_000_000


func test_a_text_needs_something_in_it() -> void:
	for text: String in ["a", " a ", "Rally\nat eight"]:
		assert_eq(_described(text), [])
	# JavaScript takes all of these off the ends, and Godot not by itself.
	for text: String in ["", " ", "\n\t", "\u00a0\u3000\ufeff"]:
		assert_eq(_described(text), [["INVALID_ANNOUNCEMENT_TEXT", 0, 0]])


func test_a_text_has_a_longest_length() -> void:
	for text: String in ["a".repeat(500), "\ufeff" + "a".repeat(500) + "\u00a0"]:
		assert_eq(_described(text), [])
	assert_eq(_described("a".repeat(501)), [["ANNOUNCEMENT_TOO_LONG", 501, 500]])


## Unlike in a description.
func test_an_emoji_counts_as_one() -> void:
	assert_eq(_described("😀".repeat(500)), [])
	assert_eq(_described("😀".repeat(501)), [["ANNOUNCEMENT_TOO_LONG", 501, 500]])


func test_the_alliance_waits_a_minute() -> void:
	for wait: Array in [[0, 60], [1, 60], [1000, 59], [59_999, 1]]:
		var ago_ms: int = wait[0]
		assert_eq(
			_described("a", true, NOW_MS - ago_ms), [["ANNOUNCEMENT_RATE_LIMITED", wait[1], 0]]
		)
	assert_eq(_described("a", true, NOW_MS - 60_000), [])


func test_lists_everything_in_the_engines_order() -> void:
	assert_eq(
		_described("", false, NOW_MS).map(func(entry: Array) -> String: return entry[0]),
		["NOT_PERMITTED", "INVALID_ANNOUNCEMENT_TEXT", "ANNOUNCEMENT_RATE_LIMITED"]
	)
	assert_eq(
		_described("a".repeat(501), false, NOW_MS).map(
			func(entry: Array) -> String: return entry[0]
		),
		["NOT_PERMITTED", "ANNOUNCEMENT_TOO_LONG", "ANNOUNCEMENT_RATE_LIMITED"]
	)


func _described(
	text: String, is_permitted: bool = true, newest_ms: int = AnnouncingRules.NEVER_MS
) -> Array:
	return AnnouncingRules.missing(is_permitted, text, newest_ms, NOW_MS).map(
		func(entry: FourXMissing) -> Array: return [entry.reason, entry.needed, entry.available]
	)
