extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const QueueLimits := preload("res://addons/4x_client/order/queue_limits.gd")

var pack: Pack


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))


## The server's number has the perks of that moment in it.
func test_a_perk_counts_until_the_moment_it_ends() -> void:
	var base := _base_with([BaseViews.perk("foreman", -10, 50)])

	assert_eq(_limits(base, 0), [5, 3, 3])
	assert_eq(_limits(base, 49_999), [5, 3, 3])
	assert_eq(_limits(base, 50_000), [3, 2, 2])


func test_every_perk_that_has_ended_is_counted() -> void:
	var perks := [
		BaseViews.perk("foreman", -10, 50),
		BaseViews.perk("builder", -10, 40),
		BaseViews.perk("shield", -10, 30),
	]

	assert_eq(_limits(_base_with(perks), 45_000), [4, 3, 3])
	assert_eq(_limits(_base_with(perks), 60_000), [2, 2, 2])


func test_a_perk_that_the_pack_does_not_have_grants_nothing() -> void:
	var perks := [BaseViews.perk("gone from the pack", -10, 50)]

	assert_eq(_limits(_base_with(perks), 60_000), [5, 3, 3])


## After a perk that was the only one to set a limit, any number of units can go again.
func test_a_perk_lets_more_marches_leave_and_makes_them_bigger() -> void:
	var details := {"type": "perk", "seconds": 9, "grants": {"marches": 2, "marchSize": 50}}
	var items := [{"id": "horn", "effect": details}]
	pack = Pack.new(PackInMemory.new({"resources": [], "buildings": [], "items": items}))
	var cases := {80: 30, 50: BaseState.NO_LIMIT}
	for size: int in cases:
		var fields := {"perks": [BaseViews.perk("horn", -4, 5)], "marchLimit": 3, "marchSize": size}
		var base := BaseViews.state(fields)
		var before_ms := BaseViews.AS_OF_MS + 4_999
		assert_eq(QueueLimits.marches(pack, base, before_ms), 3)
		assert_eq(QueueLimits.march_size(pack, base, before_ms), size)
		var expected: int = cases[size]
		assert_eq(QueueLimits.marches(pack, base, before_ms + 1), 1)
		assert_eq(QueueLimits.march_size(pack, base, before_ms + 1), expected)


func _base_with(perks: Array) -> BaseState:
	var limits := {"build": 5, "training": 3, "research": 3}
	return BaseViews.state({"perks": perks, "queueLimits": limits})


func _limits(base: BaseState, later_ms: int) -> Array[int]:
	var now_ms := BaseViews.AS_OF_MS + later_ms
	return [
		QueueLimits.builds(pack, base, now_ms),
		QueueLimits.trainings(pack, base, now_ms),
		QueueLimits.researches(pack, base, now_ms),
	]
