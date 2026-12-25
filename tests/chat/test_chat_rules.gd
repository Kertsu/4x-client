extends GutTest
## When a base can post, against the engine's rules.

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const ChatRules := preload("res://addons/4x_client/chat/chat_rules.gd")
const ChatSettings := preload("res://addons/4x_client/pack/chat_settings.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const NOW_MS := 1_767_225_600_000

var pack := Pack.new(FourXPackFolder.new("res://tests/content"))


func test_the_defaults_are_those_of_the_engine() -> void:
	for kind: String in ["world", "alliance"]:
		var chat := Pack.new(FourXPackFolder.new("res://tests/content")).chat
		var settings := ChatSettings.new(JsonRecord.of({}, "", []), chat.DEFAULT_KEEP[kind])
		assert_eq([settings.longest_text, settings.interval_seconds], [500, 5])
		assert_eq(settings.keep, 200 if kind == "world" else 500)
		assert_eq([settings.requires, settings.vip_level], [[], 0])


func test_a_text_has_to_show_something() -> void:
	for text: String in ["", " ", "\n\t", "\u200b", "\u3164", "\u202e\u2069", "\ufe0f", "\u0085"]:
		assert_eq(_fault(text), "INVALID_CHAT_TEXT", text.c_escape())
	for text: String in ["a", " a ", "\u200ba", "\u2800", "😀", ".", "\u0301"]:
		assert_eq(_fault(text), "", text.c_escape())


## The engine looks at the length first.
func test_the_length_counts_code_points_without_the_spaces_at_the_ends() -> void:
	assert_eq(_fault("  " + "😀".repeat(40) + "  "), "")
	assert_eq(_fault("😀".repeat(41)), "CHAT_TEXT_TOO_LONG")
	assert_eq(_fault("\u200b".repeat(41)), "CHAT_TEXT_TOO_LONG")
	var fault := ChatRules.fault_of(pack.chat.find("world"), "👨‍👩‍👧".repeat(9))
	assert_eq([fault.needed, fault.available], [45, 40])


func test_waits_from_the_last_post() -> void:
	var settings := pack.chat.find("world")
	var cases: Dictionary[int, int] = {
		ChatRules.NEVER_MS: 0,
		NOW_MS: 10_000,
		NOW_MS - 1: 9_999,
		NOW_MS - 9_999: 1,
		NOW_MS - 10_000: 0,
		# A server whose clock is a little ahead, and one that is far off.
		NOW_MS + 1: 10_001,
		NOW_MS + 9_999: 19_999,
		NOW_MS + 10_000: 0,
	}
	for last_ms: int in cases:
		assert_eq(ChatRules.wait_ms(settings, last_ms, NOW_MS), cases[last_ms])


func test_without_an_interval_nobody_waits() -> void:
	var entry := JsonRecord.of({"postIntervalSeconds": 0}, "", [])
	assert_eq(ChatRules.wait_ms(ChatSettings.new(entry, 200), NOW_MS, NOW_MS), 0)


func test_lists_everything_in_the_engines_order() -> void:
	var missing := ChatRules.missing(
		pack, pack.chat.find("alliance"), BaseState.new(), "", false, NOW_MS, 0, NOW_MS
	)
	assert_eq(
		missing.map(func(entry: FourXMissing) -> String: return entry.reason),
		[
			"INVALID_CHAT_TEXT",
			"NOT_IN_ALLIANCE",
			"CHAT_REQUIREMENTS_NOT_MET",
			"CHAT_REQUIREMENTS_NOT_MET",
			"CHAT_RATE_LIMITED",
		]
	)


func _fault(text: String) -> String:
	var fault := ChatRules.fault_of(pack.chat.find("world"), text)
	return fault.reason if fault else ""
