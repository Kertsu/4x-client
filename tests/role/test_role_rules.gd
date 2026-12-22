extends GutTest

const BaseViews := preload("res://tests/support/base_views.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const RoleRules := preload("res://addons/4x_client/role/role_rules.gd")

var pack: Pack


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))


func test_a_base_without_a_role_can_choose_any() -> void:
	assert_eq(_reasons({}, "mason"), [])
	assert_eq(_reasons({}, "raider"), [])


func test_a_role_is_for_good() -> void:
	assert_eq(_reasons({"role": "mason"}, "raider"), ["ROLE_ALREADY_CHOSEN"])
	assert_eq(_reasons({"role": "mason"}, "mason"), ["ROLE_ALREADY_CHOSEN"])
	assert_eq(_reasons({"role": "gone from the pack"}, "mason"), ["ROLE_ALREADY_CHOSEN"])


## The engine looks for the role first.
func test_does_not_know_every_role() -> void:
	assert_eq(_reasons({}, "wizard"), ["UNKNOWN_ROLE"])
	assert_eq(_reasons({"role": "mason"}, "wizard"), ["UNKNOWN_ROLE", "ROLE_ALREADY_CHOSEN"])


func test_says_which_role_it_is_about() -> void:
	var missing := RoleRules.missing(pack, BaseViews.state({"role": "mason"}), "raider")

	assert_eq(missing[0].id, "raider")


func _reasons(fields: Dictionary, role_id: String) -> Array[String]:
	var reasons: Array[String] = []
	for entry: FourXMissing in RoleRules.missing(pack, BaseViews.state(fields), role_id):
		reasons.append(entry.reason)
	return reasons
