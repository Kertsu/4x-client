extends GutTest
## What an army can carry, and what it has when. Whole marches are compared with the engine in the
## scenarios.

const BaseEffects := preload("res://addons/4x_client/order/base_effects.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Gathering := preload("res://addons/4x_client/march/gathering.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

## More than any army here can carry.
const PLENTY := 500.0

var pack: Pack


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content_with_nodes"))


func test_rounds_what_an_army_carries_like_the_engine() -> void:
	assert_eq(floori(_gathering({"guard": 20}, "").capacity), 100)
	assert_eq(floori(_gathering({"guard": 20}, "hauler").capacity), 114, "and not 115")
	assert_eq(_gathering({"scout": 9, "dragon": 1}, "").capacity, 0.0)
	assert_eq(_gathering({"guard": 9}, "idler").capacity, 0.0)


## Two of a stable, one of them still being built, and research.
func test_a_level_counts_once_it_is_finished() -> void:
	var view := {
		"role": "hauler",
		"buildings": {"stable": [1, 0]},
		"buildQueue": [BaseViews.build("b1", "stable", 1, 5, 1)],
		"research": {"carts": 1},
	}
	var base := BaseViews.state(view)
	var now_ms := BaseViews.AS_OF_MS
	var before := BaseEffects.at(pack, base, 0, now_ms)
	var after := BaseEffects.at(pack, base, 1, now_ms + 5000)
	assert_almost_eq(FourXEffect.total(before, "load"), 27.4, 0.0001)
	assert_almost_eq(FourXEffect.total(after, "load"), 50.0, 0.0001, "and a VIP level")
	assert_almost_eq(FourXEffect.total(after, "gatherSpeed", "food"), 50.0, 0.0001)


func test_a_pack_or_a_base_that_has_nothing_adds_nothing() -> void:
	var base := BaseViews.state({"role": "gone", "buildings": {"gone": [1]}})
	assert_eq(BaseEffects.at(pack, base, 9, BaseViews.AS_OF_MS), [])


func test_gathers_by_the_clock_and_never_more_than_there_is() -> void:
	var gathering := _gathering({"guard": 4}, "")
	assert_eq(gathering.gathered_after(0, 10_000, PLENTY), 0)
	assert_eq(gathering.gathered_after(4_999, 10_000, PLENTY), 9)
	assert_eq(gathering.gathered_after(5_000, 10_000, PLENTY), 10)
	assert_eq(gathering.gathered_after(10_000, 10_000, PLENTY), 20)
	assert_eq(gathering.gathered_after(99_000, 10_000, PLENTY), 20)
	assert_eq(gathering.gathered_after(-5, 10_000, PLENTY), 0, "a clock that is behind")
	# Somebody had taken most of it, and only the time says so.
	assert_eq(gathering.gathered_after(99_000, 3_500, PLENTY), 7)


## The army left with less speed than the base has now, so it needs 20 seconds and not 10.
func test_the_time_tells_that_an_army_is_slower() -> void:
	var gathering := _gathering({"guard": 4}, "")
	assert_eq(gathering.gathered_after(10_000, 20_000, PLENTY), 10)
	assert_eq(gathering.gathered_after(20_000, 20_000, PLENTY), 20)


## It left with room for 20, and what the base has now makes that 23.
func test_the_time_tells_that_an_army_carries_less() -> void:
	var gathering := _gathering({"guard": 4}, "")
	gathering.capacity = 23.0
	assert_eq(gathering.gathered_after(5_000, 10_000, PLENTY), 10)
	assert_eq(gathering.gathered_after(10_000, 10_000, PLENTY), 20)


## The same for a node that has less than the army can carry.
func test_never_has_more_than_a_full_node() -> void:
	var gathering := _gathering({"guard": 100}, "")
	assert_eq(gathering.gathered_after(20_000, 40_000, 40.0), 20)
	assert_eq(gathering.gathered_after(40_000, 40_000, 40.0), 40)


## At the grove, two a second.
func _gathering(army: Dictionary[String, int], role_id: String) -> Gathering:
	var base := BaseViews.state({"role": role_id} if role_id else {})
	var effects := BaseEffects.at(pack, base, 0, BaseViews.AS_OF_MS)
	return Gathering.of(pack, pack.map.nodes["grove"], army, effects)
