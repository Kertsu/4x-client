extends GutTest

const JoiningRules := preload("res://addons/4x_client/alliance/joining_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const NOW_MS := 1_800_000_000_000


func test_a_member_can_not_be_in_another_one() -> void:
	assert_eq(_described(JoiningRules.missing(false, 0, NOW_MS)), [])
	assert_eq(
		_described(JoiningRules.missing(true, NOW_MS + 1, NOW_MS)), [["ALREADY_IN_ALLIANCE", 0, 0]]
	)


func test_the_wait_is_over_at_its_last_moment() -> void:
	assert_eq(
		_described(JoiningRules.missing(false, NOW_MS + 1001, NOW_MS)),
		[["ALLIANCE_COOLDOWN", 2, 0]]
	)
	assert_eq(_described(JoiningRules.missing(false, NOW_MS, NOW_MS)), [])


func test_an_alliance_is_full_by_the_pack() -> void:
	assert_eq(_described(JoiningRules.missing_for_approving(_pack({"allianceSize": 3}), 2)), [])
	assert_eq(
		_described(JoiningRules.missing_for_approving(_pack({"allianceSize": 3}), 3)),
		[["ALLIANCE_FULL", 3, 3]]
	)
	assert_eq(_described(JoiningRules.missing_for_approving(_pack({}), 1000)), [])


func _pack(settings: Dictionary) -> Pack:
	return Pack.new(PackInMemory.new({"resources": [], "buildings": [], "base": settings}))


func _described(missing: Array[FourXMissing]) -> Array:
	return missing.map(
		func(entry: FourXMissing) -> Array: return [entry.reason, entry.needed, entry.available]
	)
