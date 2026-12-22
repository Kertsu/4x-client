extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const ItemRules := preload("res://addons/4x_client/item/item_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const NOW_MS := BaseViews.AS_OF_MS

var pack: Pack
var base: BaseState
var build: FourXJob
var training: FourXJob


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))
	base = (
		BaseViews
		. state(
			{
				"buildQueue": [BaseViews.build("b1", "hall", 2, 60)],
				"trainingQueue": [BaseViews.training("t1", "guard", 5, 60)],
				"items":
				{
					"food-crate": 3,
					"speed-up": 3,
					"build-speed-up": 3,
					"training-speed-up": 3,
					"builder": 3,
				},
			}
		)
	)
	build = base.jobs()[0]
	training = base.jobs()[1]


func test_nothing_is_missing_for_what_can_be_used() -> void:
	assert_eq(_reasons("food-crate", 3), [])
	assert_eq(_reasons("speed-up", 3, build), [])
	assert_eq(_reasons("speed-up", 3, training), [])


func test_the_base_needs_as_many_as_are_used() -> void:
	var missing := _missing("food-crate", 4)

	assert_eq(missing.size(), 1)
	assert_eq(missing[0].reason, "INSUFFICIENT_ITEMS")
	assert_eq([missing[0].id, missing[0].needed, missing[0].available], ["food-crate", 4, 3])


func test_the_server_takes_only_so_many_in_one_request() -> void:
	assert_eq(_reasons("food-crate", 0), ["BAD_REQUEST"])
	assert_eq(_reasons("food-crate", -1), ["BAD_REQUEST"])
	assert_eq(_reasons("food-crate", 10_000), ["INSUFFICIENT_ITEMS"])

	var too_many := _missing("food-crate", 10_001)[0]
	assert_eq([too_many.reason, too_many.id], ["BAD_REQUEST", "food-crate"])
	assert_eq([too_many.needed, too_many.available], [10_001, 10_000])


func test_a_speed_up_works_only_on_the_jobs_it_is_for() -> void:
	assert_eq(_reasons("build-speed-up", 1, build), [])
	assert_eq(_reasons("build-speed-up", 1, training), ["INVALID_TARGET"])
	assert_eq(_reasons("training-speed-up", 1, training), [])
	assert_eq(_reasons("training-speed-up", 1, build), ["INVALID_TARGET"])


func test_a_speed_up_needs_a_job_that_still_runs() -> void:
	assert_eq(_reasons("speed-up", 1, null), ["INVALID_TARGET"])
	assert_eq(_reasons("speed-up", 1, FourXBuild.new("", 0, "hall", 0, 2)), ["INVALID_TARGET"])
	assert_eq(_reasons("speed-up", 1, FourXBuild.new("b0", 0, "hall", 0, 2)), ["INVALID_TARGET"])
	assert_eq(_reasons("speed-up", 1, build, 59_999), [])
	assert_eq(_reasons("speed-up", 1, build, 60_000), ["INVALID_TARGET"])


func test_other_items_do_not_care_about_a_job() -> void:
	assert_eq(_reasons("food-crate", 1, build), [])
	assert_eq(_reasons("food-crate", 1, build, 60_000), [])


func test_lists_everything_that_is_missing_at_once() -> void:
	assert_eq(_reasons("speed-up", 10_001), ["BAD_REQUEST", "INSUFFICIENT_ITEMS", "INVALID_TARGET"])


func test_does_not_know_every_item() -> void:
	assert_eq(_reasons("wand", 1), ["UNKNOWN_ITEM"])
	assert_eq(_reasons("wand", 0), ["BAD_REQUEST", "UNKNOWN_ITEM"])


func test_does_not_use_what_it_can_not_do() -> void:
	assert_eq(_reasons("builder", 1), [FourXResult.ITEM_NOT_SUPPORTED])
	assert_eq(_reasons("builder", 9), [FourXResult.ITEM_NOT_SUPPORTED])
	assert_eq(_reasons("builder", 0), [FourXResult.ITEM_NOT_SUPPORTED])


func _missing(
	item_id: String, count: int, job: FourXJob = null, later_ms: int = 0
) -> Array[FourXMissing]:
	return ItemRules.missing(pack, base, item_id, count, job, NOW_MS + later_ms)


func _reasons(
	item_id: String, count: int, job: FourXJob = null, later_ms: int = 0
) -> Array[String]:
	var reasons: Array[String] = []
	for entry: FourXMissing in _missing(item_id, count, job, later_ms):
		reasons.append(entry.reason)
	return reasons
