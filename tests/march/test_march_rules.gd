extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const MarchRules := preload("res://addons/4x_client/march/march_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const NOW_MS := BaseViews.AS_OF_MS

var pack: Pack
## A base that can send anything. A test takes away what it is about.
var view: Dictionary


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))
	view = {"units": {"guard": 10, "carrier": 5, "archer": 5}, "marchLimit": 2}


func test_nothing_is_missing_for_an_army_that_can_leave() -> void:
	assert_eq(_reasons("den", {"guard": 10, "carrier": 5}), [])


func test_lists_everything_at_once_in_the_order_of_the_server() -> void:
	view["marchLimit"] = 0
	view["marchSize"] = 3
	var missing := _missing("lair", {"zebra": 0, "guard": 11, "carrier": 0, "archer": 1})
	var found := missing.map(
		func(entry: FourXMissing) -> Array: return [entry.reason, entry.id, entry.needed]
	)

	assert_eq(
		found,
		[
			["RALLY_REQUIRED", "lair", 0],
			["UNIT_CANNOT_FIGHT", "archer", 0],
			["INVALID_COUNT", "carrier", 0],
			["UNKNOWN_UNIT", "zebra", 0],
			["MARCH_LIMIT_REACHED", "", 0],
			["MARCH_SIZE_EXCEEDED", "", 12],
			["INSUFFICIENT_UNITS", "guard", 11],
		]
	)
	assert_eq(missing[5].available, 3)
	assert_eq(missing[6].available, 10)


func test_needs_somebody_to_send() -> void:
	assert_eq(_reasons("den", {}), ["INVALID_COUNT"])


func test_an_unknown_place_has_nothing_else_to_say() -> void:
	assert_eq(_reasons("nowhere", {"dragon": 1}), ["UNKNOWN_SPAWN"])


func test_a_node_asks_for_the_same_but_has_no_rally() -> void:
	view["marchLimit"] = 0
	view["marchSize"] = 3
	var found: Array[String] = []
	var base := BaseViews.state(view)
	for entry: FourXMissing in MarchRules.missing_for_node(
		pack, base, "meadow", {"guard": 11}, NOW_MS
	):
		found.append(entry.reason)
	assert_eq(found, ["MARCH_LIMIT_REACHED", "MARCH_SIZE_EXCEEDED", "INSUFFICIENT_UNITS"])
	var unknown := MarchRules.missing_for_node(pack, base, "den", {"dragon": 1}, NOW_MS)
	assert_eq([unknown.size(), unknown[0].reason, unknown[0].id], [1, "UNKNOWN_NODE", "den"])


func test_a_limit_of_no_units_is_a_limit() -> void:
	view["marchSize"] = 0
	assert_eq(_reasons("den", {"guard": 1}), ["MARCH_SIZE_EXCEEDED"])


func test_units_count_once_they_are_trained() -> void:
	view["trainingQueue"] = [BaseViews.training("t1", "guard", 5, 30)]
	assert_eq(_reasons("den", {"guard": 15}), ["INSUFFICIENT_UNITS"])

	var base := BaseViews.state(view)
	assert_eq(MarchRules.missing(pack, base, "den", {"guard": 15}, NOW_MS + 30_000), [])


## Whoever is on the way home still takes up a place, and so does what the client can't send.
func test_counts_every_march_that_is_out() -> void:
	var gathering := BaseViews.march("m2", "", 5, 20)
	gathering["phase"] = "gathering"
	view["marches"] = [
		BaseViews.march("m1", "den", -3, 3, "no-target"),
		gathering,
		BaseViews.march("m3", "den", -30, -20, "no-target"),
	]
	var missing := _missing("den", {"guard": 1})

	assert_eq(missing.size(), 1)
	assert_eq(missing[0].reason, "MARCH_LIMIT_REACHED")
	assert_eq([missing[0].needed, missing[0].available], [2, 2])


## Both numbers are the engine's.
func test_the_way_is_a_straight_line_from_the_middle_of_the_base() -> void:
	var home := Rect2i(2, 0, 2, 2)
	assert_eq(MarchRules.travel_seconds(pack, home, Vector2i(0, 0)), 3)
	assert_eq(MarchRules.travel_seconds(pack, home, Vector2i(2, 2)), 2)
	assert_eq(MarchRules.travel_seconds(pack, home, Vector2i(2, 0)), 1, "never less")
	assert_eq(MarchRules.travel_seconds(pack, Rect2i(1, 1, 1, 1), Vector2i(4, 5)), 5)
	assert_eq(MarchRules.travel_seconds(pack, Rect2i(1, 1, 1, 1), Vector2i(1, 1)), 1)


## 60 and 17.5 tiles make 62.5, and the engine's way to say so is a tiny bit more than that.
func test_rounds_a_way_like_the_engine() -> void:
	var layout := {"width": 99, "height": 99, "secondsPerTile": 2}
	var kinds := {"resources": [], "buildings": [], "map": layout}
	var big := Pack.new(PackInMemory.new(kinds))

	assert_eq(MarchRules.travel_seconds(big, Rect2i(0, 0, 1, 2), Vector2i(60, 18)), 126)


func _reasons(spawn_id: String, army: Dictionary[String, int]) -> Array[String]:
	var found: Array[String] = []
	for entry: FourXMissing in _missing(spawn_id, army):
		found.append(entry.reason)
	return found


func _missing(spawn_id: String, army: Dictionary[String, int]) -> Array[FourXMissing]:
	return MarchRules.missing(pack, BaseViews.state(view), spawn_id, army, NOW_MS)
