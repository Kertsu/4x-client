extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const HelpRules := preload("res://addons/4x_client/alliance/help_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const NOW_MS := 1_000

var pack := Pack.new(FourXPackFolder.new("res://tests/content_with_help"))
var base: BaseState


func before_each() -> void:
	base = BaseState.new()
	base._builds = [_build("hall", 0, 1), _build("hut", 1, 2)]


func test_asks_for_a_running_upgrade_once() -> void:
	assert_eq(_missing(_build("hall", 0, 1), false), [])
	assert_eq(_missing(_build("hut", 1, 2), false), [])
	assert_eq(
		_missing(_build("hall", 0, 1), true), [["BUILD_HELP_ALREADY_REQUESTED", "hall", 0, 0]]
	)


func test_knows_no_other_upgrade() -> void:
	for wrong: FourXBuild in [
		_build("hall", 0, 2), _build("hut", 0, 2), _build("shed", 0, 1), _build("tower", 0, 1)
	]:
		assert_eq(_missing(wrong, true), [["UNKNOWN_ACTIVE_UPGRADE", wrong.building_id, 0, 0]])


## A slot that the pack has lost, while something was built there.
func test_a_slot_has_to_be_in_the_pack() -> void:
	base._builds.append(_build("hall", 1, 1))
	assert_eq(_missing(_build("hall", 1, 1), false), [["UNKNOWN_SLOT", "hall", 1, 1]])


func test_an_upgrade_that_has_ended_is_none() -> void:
	base._builds[0].ends_ms = NOW_MS
	assert_eq(_missing(_build("hall", 0, 1), false), [["UNKNOWN_ACTIVE_UPGRADE", "hall", 0, 0]])


func test_lists_everything_that_is_missing_for_helping() -> void:
	assert_eq(HelpRules.missing_for_helping(false, false, 1, 2), [])
	var missing := HelpRules.missing_for_helping(true, true, 2, 2)
	assert_eq(
		_described(missing),
		[
			["BUILD_HELP_SELF", "", 0, 0],
			["BUILD_HELP_ALREADY_GIVEN", "", 0, 0],
			["BUILD_HELP_LIMIT_REACHED", "", 2, 2]
		]
	)


func test_a_pack_can_have_no_build_help() -> void:
	assert_true(HelpRules.is_enabled(pack))
	assert_false(HelpRules.is_enabled(Pack.new(FourXPackFolder.new("res://tests/content"))))


func _build(building_id: String, slot: int, level: int) -> FourXBuild:
	return FourXBuild.new("any", NOW_MS + 1, building_id, slot, level)


func _missing(build: FourXBuild, is_asked: bool) -> Array:
	return _described(HelpRules.missing_for_asking(pack, base, build, is_asked, NOW_MS))


func _described(missing: Array[FourXMissing]) -> Array:
	return missing.map(
		func(entry: FourXMissing) -> Array:
			return [entry.reason, entry.id, entry.needed, entry.available]
	)
