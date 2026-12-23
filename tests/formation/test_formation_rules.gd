extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Formation := preload("res://addons/4x_client/base/formation.gd")
const FormationRules := preload("res://addons/4x_client/formation/formation_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const NOW_MS := BaseViews.AS_OF_MS

var pack: Pack
## A base with three formations. The third is there for as long as the perk lasts.
var view: Dictionary


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))
	view = {
		"units": {"guard": 10, "archer": 5, "dragon": 3},
		"perks": [BaseViews.perk("foreman", -10, 50)],
		"marchLimit": 3,
		"formations":
		[
			{"army": {"guard": 4}, "defends": true},
			{"army": {}, "defends": false},
			{"army": {"guard": 9}, "defends": false},
		],
	}


func test_the_last_one_goes_at_the_moment_the_perk_ends() -> void:
	assert_eq(_armies(NOW_MS + 49_999), [{"guard": 4}, {}, {"guard": 9}])
	assert_eq(_armies(NOW_MS + 50_000), [{"guard": 4}, {}])


## The perk of the game's pack can give more than the one of the server's.
func test_never_has_fewer_than_none() -> void:
	view["marchLimit"] = 0
	assert_eq(_armies(NOW_MS + 50_000), [])


## A perk that has begun lets more leave, but only the server knows who is in that formation.
func test_never_has_more_than_the_server_said() -> void:
	view["marchLimit"] = 4
	assert_eq(_armies(NOW_MS).size(), 3)


func test_reads_whether_one_guards_the_base() -> void:
	var defending := BaseViews.state(view).formations().map(
		func(formation: Formation) -> bool: return formation.defends
	)
	assert_eq(defending, [true, false, false])


func test_only_those_the_base_has_can_be_saved() -> void:
	assert_eq(_missing(0, {}, NOW_MS), [])
	assert_eq(_missing(2, {"guard": 1}, NOW_MS + 49_999), [])
	assert_eq(_missing(2, {"guard": 1}, NOW_MS + 50_000), [["UNKNOWN_FORMATION", "", 2, 2]])
	assert_eq(_missing(3, {}, NOW_MS), [["UNKNOWN_FORMATION", "", 3, 3]])
	assert_eq(_missing(-1, {}, NOW_MS), [["UNKNOWN_FORMATION", "", -1, 3]])


## The engine looks for the formation first.
func test_lists_everything_at_once_in_the_order_of_the_server() -> void:
	assert_eq(
		_missing(5, {"zebra": 1, "guard": 0}, NOW_MS),
		[
			["UNKNOWN_FORMATION", "", 5, 3],
			["INVALID_COUNT", "guard", 0, 0],
			["UNKNOWN_UNIT", "zebra", 0, 0],
		]
	)


func test_more_than_there_are_and_than_may_go_is_fine() -> void:
	view["marchSize"] = 1
	assert_eq(_missing(0, {"guard": 5000}, NOW_MS), [])


func test_at_most_those_at_home_can_go() -> void:
	assert_eq(_at_home({"guard": 4}), {"guard": 4})
	assert_eq(_at_home({"guard": 11}), {"guard": 10})
	assert_eq(_at_home({}), {})


## The server refuses an army with 0 of a unit, and with one that can't fight or isn't in the pack.
func test_whoever_can_not_go_is_left_out() -> void:
	assert_eq(_at_home({"guard": 1, "carrier": 2}), {"guard": 1})
	assert_eq(_at_home({"guard": 1, "archer": 2}), {"guard": 1})
	assert_eq(_at_home({"guard": 1, "dragon": 2}), {"guard": 1})


func test_units_count_once_they_are_trained() -> void:
	view["trainingQueue"] = [BaseViews.training("t1", "guard", 5, 30)]
	assert_eq(_at_home({"guard": 20}), {"guard": 10})
	assert_eq(_at_home({"guard": 20}, NOW_MS + 30_000), {"guard": 15})


## The rest is as in the engine's own tests of `garrison`.
func test_nobody_defends_without_a_formation_that_guards() -> void:
	_set_formations([[{"guard": 3}, false], [{}, false]])
	assert_eq(_garrison(), {})


func test_each_unit_defends_once() -> void:
	view["units"] = {"guard": 5, "carrier": 2}
	_set_formations([[{"guard": 3}, true], [{"guard": 4, "carrier": 2}, false]])
	assert_eq(_garrison(), {"guard": 3})
	_set_formations([[{"guard": 3}, true], [{"guard": 4, "carrier": 2}, true]])
	assert_eq(_garrison(), {"guard": 5, "carrier": 2})
	_set_formations([[{"guard": 9}, true], [{"guard": 4, "carrier": 1}, true]])
	assert_eq(_garrison(), {"guard": 5, "carrier": 1})


func test_whoever_is_not_at_home_is_not_in_the_garrison() -> void:
	_set_formations([[{"carrier": 4}, true], [{}, true]])
	assert_eq(_garrison(), {})


## The engine asks only the base who is at home, and not the pack.
func test_units_that_the_pack_would_not_let_go_defend() -> void:
	_set_formations([[{"dragon": 9, "archer": 1}, true]])
	assert_eq(_garrison(), {"dragon": 3, "archer": 1})


func test_the_garrison_grows_at_the_moment_units_are_trained() -> void:
	view["trainingQueue"] = [BaseViews.training("t1", "guard", 5, 30)]
	_set_formations([[{"guard": 12}, true], [{"guard": 9}, true]])
	assert_eq(_garrison(NOW_MS + 29_999), {"guard": 10})
	assert_eq(_garrison(NOW_MS + 30_000), {"guard": 15})


func test_a_formation_that_goes_with_a_perk_defends_no_more() -> void:
	_set_formations([[{"guard": 4}, true], [{}, false], [{"guard": 4}, true]])
	assert_eq(_garrison(NOW_MS + 49_999), {"guard": 8})
	assert_eq(_garrison(NOW_MS + 50_000), {"guard": 4})


## Each is an army and whether it guards the base.
func _set_formations(entries: Array) -> void:
	view["formations"] = entries.map(
		func(entry: Array) -> Dictionary: return {"army": entry[0], "defends": entry[1]}
	)


func _garrison(now_ms: int = NOW_MS) -> Dictionary[String, int]:
	return FormationRules.garrison(pack, BaseViews.state(view), now_ms)


func _armies(now_ms: int) -> Array:
	return FormationRules.usable(pack, BaseViews.state(view), now_ms).map(
		func(formation: Formation) -> Dictionary: return formation.army
	)


func _at_home(army: Dictionary[String, int], now_ms: int = NOW_MS) -> Dictionary[String, int]:
	return FormationRules.at_home(pack, BaseViews.state(view), army, now_ms)


func _missing(slot: int, army: Dictionary[String, int], now_ms: int) -> Array:
	return FormationRules.missing(pack, BaseViews.state(view), slot, army, now_ms).map(
		func(entry: FourXMissing) -> Array:
			return [entry.reason, entry.id, entry.needed, entry.available]
	)
