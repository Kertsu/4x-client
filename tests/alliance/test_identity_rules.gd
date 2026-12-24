extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const IdentityRules := preload("res://addons/4x_client/alliance/identity_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const NOW_MS := 1_800_000_000_000
const TAGS := {
	"allianceTag":
	{
		"minLength": 2,
		"maxLength": 4,
		"changeCooldownSeconds": 60,
		"changeCost": {"resources": {"food": 5}, "items": {"seal": 2}}
	}
}


func test_only_what_is_another_one_changes() -> void:
	assert_eq(_changes("New", "NEW"), {"name": "New", "tag": "NEW"})
	assert_eq(_changes(" New ", "HALL"), {"name": " New "})
	assert_eq(_changes("The Hall", "hall"), {"tag": "hall"})
	assert_eq(_changes("the hall", ""), {"name": "the hall"})
	assert_eq(_changes("\tThe Hall ", "HALL"), {})
	assert_eq(_changes("", ""), {})
	assert_eq(_changes(" ", " HALL"), {"name": " ", "tag": " HALL"})


## The server says what is wrong with them then.
func test_everything_changes_while_nobody_knows_the_alliance() -> void:
	assert_eq(IdentityRules.changes(" ", "HALL", "", ""), {"name": " ", "tag": "HALL"})


## Such as an alliance from before the pack had tags, and a tag from before it had other rules.
func test_what_stays_the_same_does_not_have_to_fit_the_pack() -> void:
	assert_eq(_reasons({}), [])
	assert_eq(_reasons({"name": "New"}, true, IdentityRules.NEVER_MS, {}), [])
	assert_eq(_reasons({"tag": "NEW"}, true, IdentityRules.NEVER_MS, {}), ["INVALID_TAG"])


func test_lists_everything_in_the_engines_order() -> void:
	var long := "a".repeat(65)
	assert_eq(
		_reasons({"name": " ", "tag": long}, false, NOW_MS - 59_999),
		[
			"BAD_REQUEST",
			"NOT_PERMITTED",
			"INVALID_NAME",
			"INVALID_TAG",
			"IDENTITY_COOLDOWN",
			"INSUFFICIENT_RESOURCES",
			"INSUFFICIENT_ITEMS",
		]
	)
	assert_eq(_reasons({}, false, NOW_MS - 59_999), ["NOT_PERMITTED"])
	assert_eq(_reasons({"name": "New"}, true, NOW_MS, {}), [], "no tags, no wait")


func test_the_wait_is_over_on_the_millisecond() -> void:
	assert_has(_reasons({"tag": "NEW"}, true, NOW_MS - 59_999), "IDENTITY_COOLDOWN")
	assert_does_not_have(_reasons({"tag": "NEW"}, true, NOW_MS - 60_000), "IDENTITY_COOLDOWN")


func test_says_how_much_is_missing() -> void:
	var missing := _missing({"tag": "A"}, true, NOW_MS - 58_999)
	assert_eq(
		missing.map(
			func(entry: FourXMissing) -> Array: return [entry.id, entry.needed, entry.available]
		),
		[["A", 1, 2], ["", 2, 0], ["food", 5, 0], ["seal", 2, 0]]
	)


func _changes(new_name: String, tag: String) -> Dictionary[String, String]:
	return IdentityRules.changes(new_name, tag, "The Hall", "HALL")


func _reasons(
	new: Dictionary[String, String],
	is_permitted: bool = true,
	changed_ms: int = IdentityRules.NEVER_MS,
	settings: Dictionary = TAGS
) -> Array:
	return _missing(new, is_permitted, changed_ms, settings).map(
		func(entry: FourXMissing) -> String: return entry.reason
	)


## On a base that has nothing.
func _missing(
	new: Dictionary[String, String],
	is_permitted: bool,
	changed_ms: int,
	settings: Dictionary = TAGS
) -> Array[FourXMissing]:
	var pack := Pack.new(PackInMemory.new({"base": settings, "resources": [], "buildings": []}))
	return IdentityRules.missing(pack, BaseState.new(), is_permitted, new, changed_ms, NOW_MS)
