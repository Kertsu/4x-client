extends GutTest

const BaseViews := preload("res://tests/support/base_views.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RenameRules := preload("res://addons/4x_client/rename/rename_rules.gd")

const NOW_MS := BaseViews.AS_OF_MS
const RIGHT := {"grants": {"rename": 1}}

var kinds: Dictionary


func before_each() -> void:
	kinds = {"resources": [{"id": "gems", "premium": true}], "buildings": []}


func test_nobody_has_the_right_by_themselves() -> void:
	assert_eq(_reasons("Rex"), ["RENAME_NOT_ALLOWED"])
	kinds["base"] = {"grants": {"rename": 0, "buildQueues": 1}}
	assert_eq(_reasons("Rex"), ["RENAME_NOT_ALLOWED"])
	kinds["base"] = RIGHT
	assert_eq(_reasons("Rex"), [])


## Only its level of now counts, in any slot, and a build counts from the moment it ends.
func test_a_building_gives_the_right() -> void:
	var levels := [{"buildSeconds": 1}, RIGHT.merged({"buildSeconds": 1}), {"buildSeconds": 1}]
	kinds["buildings"] = [{"id": "hall", "levels": levels, "slots": [{}, {}]}]
	assert_eq(_reasons("Rex", {"buildings": {"hall": [1, 0]}}), ["RENAME_NOT_ALLOWED"])
	assert_eq(_reasons("Rex", {"buildings": {"hall": [1, 2]}}), [])
	assert_eq(_reasons("Rex", {"buildings": {"hall": [3, 0]}}), ["RENAME_NOT_ALLOWED"])
	assert_eq(_reasons("Rex", {"buildings": {"gone": [2]}}), ["RENAME_NOT_ALLOWED"])

	var build := BaseViews.build("b1", "hall", 2, 60)
	var building := {"buildings": {"hall": [1, 0]}, "buildQueue": [build]}
	assert_eq(_reasons("Rex", building, 59_999), ["RENAME_NOT_ALLOWED"])
	assert_eq(_reasons("Rex", building, 60_000), [])


func test_research_gives_the_right() -> void:
	var levels := [RIGHT.merged({"researchSeconds": 1}), {"researchSeconds": 1}]
	kinds["research"] = [{"id": "writing", "levels": levels}]

	assert_eq(_reasons("Rex", {"research": {"writing": 1}}), [])
	assert_eq(_reasons("Rex", {"research": {"writing": 2}}), ["RENAME_NOT_ALLOWED"])


func test_a_role_gives_the_right() -> void:
	kinds["roles"] = [RIGHT.merged({"id": "herald"}), {"id": "mason"}]

	assert_eq(_reasons("Rex", {"role": "herald"}), [])
	assert_eq(_reasons("Rex", {"role": "mason"}), ["RENAME_NOT_ALLOWED"])


func test_a_perk_gives_the_right_until_the_moment_it_ends() -> void:
	var effect := RIGHT.merged({"type": "perk", "seconds": 60})
	kinds["items"] = [{"id": "ink", "effect": effect}]
	var fields := {"perks": [BaseViews.perk("ink", -10, 50), BaseViews.perk("gone", -10, 90)]}

	assert_eq(_reasons("Rex", fields, 49_999), [])
	assert_eq(_reasons("Rex", fields, 50_000), ["RENAME_NOT_ALLOWED"])


## Which grants those are is up to the caller, so the pack alone gives nothing.
func test_a_vip_level_gives_the_right() -> void:
	kinds["vip"] = {"levels": [{"points": 0}, RIGHT.merged({"points": 9})]}
	assert_eq(_reasons("Rex"), ["RENAME_NOT_ALLOWED"])

	var pack := Pack.new(PackInMemory.new(kinds))
	for grants: Dictionary[String, int] in pack.vip.grants():
		var missing := RenameRules.missing(
			pack, BaseViews.state({}), "Rex", "Old", 0, NOW_MS, [grants]
		)
		assert_eq(missing.is_empty(), "rename" in grants)


func test_says_everything_in_the_order_of_the_engine() -> void:
	kinds["profile"] = _profile()
	var missing := _missing("Rex", {}, 0, NOW_MS + 1500)
	assert_eq(
		_reasons_of(missing),
		["RENAME_NOT_ALLOWED", "RENAME_COOLDOWN", "INSUFFICIENT_RESOURCES", "INSUFFICIENT_ITEMS"]
	)
	assert_eq(missing[1].needed, 2)
	assert_eq([missing[2].id, missing[2].needed], ["gems", 10])
	assert_eq([missing[3].id, missing[3].needed], ["tag", 1])

	assert_eq(_reasons_of(_missing("R", {}, 0, NOW_MS + 1500))[1], "INVALID_NAME")
	assert_eq(_reasons_of(_missing("Rex", {}, 1500, NOW_MS + 1500)).size(), 3)


func test_the_same_name_needs_nothing() -> void:
	kinds["profile"] = _profile()

	assert_eq(_reasons(" Old\u00a0"), [])
	assert_eq(_reasons("OLD")[0], "RENAME_NOT_ALLOWED")


func test_an_unknown_name_is_like_no_other() -> void:
	var pack := Pack.new(PackInMemory.new(kinds))
	for new_name: String in ["", "  ", "Rex"]:
		var missing := RenameRules.missing(pack, BaseViews.state({}), new_name, "", 0, NOW_MS)
		assert_eq(missing[0].reason, "RENAME_NOT_ALLOWED")


## All that JavaScript's `trim()` takes off, and some that look like it.
func test_takes_every_space_off_the_ends_that_the_engine_does() -> void:
	var codes := [0x9, 0xa, 0xb, 0xc, 0xd, 0x20, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f]
	for code: int in codes + range(0x2000, 0x200b) + [0x3000, 0xfeff]:
		var space := String.chr(code)
		assert_eq(RenameRules.trimmed(space + "R x" + space), "R x", "%x" % code)
	for code: int in [0x1, 0x1f, 0x85, 0x180e, 0x200b, 0x2060]:
		var other := String.chr(code)
		assert_eq(RenameRules.trimmed(other + "Rex"), other + "Rex", "%x" % code)


func test_says_what_is_wrong_with_a_name() -> void:
	kinds["base"] = RIGHT
	var short := _missing(" é ")[0]
	assert_eq([short.reason, short.id], ["INVALID_NAME", "é"])
	assert_eq([short.needed, short.available], [1, 3])
	var long := _missing("𠮷".repeat(17))[0]
	assert_eq([long.needed, long.available], [17, 16])
	var strange := _missing("R.x")[0]
	assert_eq([strange.id, strange.needed, strange.available], ["R.x", 0, 0])

	assert_eq(_missing("").size(), 1)
	assert_eq(_missing(".").size(), 2)
	assert_eq(_missing("𠮷".repeat(16)).size(), 0)


## `U+088F` is a letter since Unicode 17, which Godot doesn't have yet.
func test_leaves_letters_it_has_never_heard_of_to_the_server() -> void:
	kinds["base"] = RIGHT

	assert_eq(_reasons("Rex\u088f"), [])


func test_knows_what_a_name_costs() -> void:
	kinds["profile"] = _profile()
	var cost := RenameRules.cost(Pack.new(PackInMemory.new(kinds)))

	assert_eq([cost.resources, cost.items, cost.seconds], [{"gems": 10}, {"tag": 1}, 0])


func _profile() -> Dictionary:
	var avatars := [{"id": "a", "default": true}]
	return {"avatars": avatars, "renameCost": {"resources": {"gems": 9.5}, "items": {"tag": 1}}}


func _missing(
	new_name: String, fields: Dictionary = {}, later_ms: int = 0, wait_ends_ms: int = 0
) -> Array[FourXMissing]:
	var pack := Pack.new(PackInMemory.new(kinds))
	assert_eq(pack.problems, [])
	var base := BaseViews.state(fields)
	return RenameRules.missing(pack, base, new_name, "Old", wait_ends_ms, NOW_MS + later_ms)


func _reasons(new_name: String, fields: Dictionary = {}, later_ms: int = 0) -> Array[String]:
	return _reasons_of(_missing(new_name, fields, later_ms))


func _reasons_of(missing: Array[FourXMissing]) -> Array[String]:
	var reasons: Array[String] = []
	for entry: FourXMissing in missing:
		reasons.append(entry.reason)
	return reasons
