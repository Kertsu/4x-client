extends GutTest

const FoundingRules := preload("res://addons/4x_client/alliance/founding_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const NOW_MS := 1_800_000_000_000
const TAGS := {"allianceTag": {"minLength": 2, "maxLength": 4}}


func test_a_pack_with_tags_wants_one() -> void:
	assert_eq(_missing("The Hall", "HALL"), [])
	assert_eq(_missing("The Hall", ""), [["INVALID_TAG", "", 0, 2]])
	assert_eq(_missing("The Hall", "A"), [["INVALID_TAG", "A", 1, 2]])
	assert_eq(_missing("The Hall", "ABCDE"), [["INVALID_TAG", "ABCDE", 5, 4]])


func test_a_pack_without_tags_takes_none() -> void:
	assert_eq(_missing("The Hall", "", {}), [])
	assert_eq(_missing("The Hall", "HALL", {}), [["INVALID_TAG", "HALL", 4, 0]])


func test_a_tag_has_letters_and_digits_of_any_script() -> void:
	for good: String in ["Ab1", "Дом", "٣٤", "𠮷𠮷𠮷𠮷", "ßé"]:
		assert_eq(_missing("The Hall", good), [], good)
	for bad: String in ["A B", "AB ", " AB", "AB\n", "\nAB", "A-B", "A_B", "😀😀", "²³", "e\u0301"]:
		assert_eq(_missing("The Hall", bad), [["INVALID_TAG", bad, 0, 0]], bad)


## A letter of a Unicode that is newer than Godot's is for the server to judge.
func test_leaves_a_letter_nobody_knows_to_the_server() -> void:
	assert_eq(_missing("The Hall", "A\u0378"), [])


func test_a_name_takes_everything_but_nothing() -> void:
	assert_eq(_missing("!", "HALL"), [])
	assert_eq(_missing("a".repeat(64), "HALL"), [])
	assert_eq(_missing("😀".repeat(64), "HALL"), [])
	assert_eq(_missing(" \u3000\ufeff", "HALL"), [["INVALID_NAME", "", 0, 1]])
	assert_eq(_missing("", "HALL"), [["BAD_REQUEST", "", 0, 64], ["INVALID_NAME", "", 0, 1]])
	var long := "a".repeat(65)
	assert_eq(_missing(long, "HALL"), [["BAD_REQUEST", long, 65, 64]])


func test_lists_everything_in_the_engines_order() -> void:
	var long := "a".repeat(65)
	assert_eq(
		_reasons("  ", long, false, NOW_MS + 1),
		["BAD_REQUEST", "ALLIANCE_COOLDOWN", "INVALID_NAME", "INVALID_TAG"]
	)
	assert_eq(_reasons(" ", "!!", true), ["ALREADY_IN_ALLIANCE", "INVALID_NAME", "INVALID_TAG"])


func test_counts_the_wait_in_whole_seconds() -> void:
	assert_eq(_reasons("The Hall", "HALL", false, NOW_MS), [])
	var missing := FoundingRules.missing(
		_pack(TAGS), false, NOW_MS + 1001, "The Hall", "HALL", NOW_MS
	)
	assert_eq([missing[0].reason, missing[0].needed], ["ALLIANCE_COOLDOWN", 2])


## Whoever is in one can't be waiting on the server, however late the client's own clock is.
func test_a_member_does_not_wait() -> void:
	assert_eq(_reasons("The Hall", "HALL", true, NOW_MS + 1), ["ALREADY_IN_ALLIANCE"])


func _missing(alliance_name: String, tag: String, settings: Dictionary = TAGS) -> Array[Array]:
	var found: Array[Array] = []
	for entry: FourXMissing in FoundingRules.missing(
		_pack(settings), false, FoundingRules.NO_WAIT_MS, alliance_name, tag, NOW_MS
	):
		found.append([entry.reason, entry.id, entry.needed, entry.available])
	return found


func _reasons(
	alliance_name: String, tag: String, is_member: bool, wait_ends_ms: int = 0
) -> Array[String]:
	var found: Array[String] = []
	for entry: FourXMissing in FoundingRules.missing(
		_pack(TAGS), is_member, wait_ends_ms, alliance_name, tag, NOW_MS
	):
		found.append(entry.reason)
	return found


func _pack(settings: Dictionary) -> Pack:
	return Pack.new(PackInMemory.new({"resources": [], "buildings": [], "base": settings}))
