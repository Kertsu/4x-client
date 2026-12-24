extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const ItemRules := preload("res://addons/4x_client/item/item_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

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
	var wand := {"id": "wand", "effect": {"type": "magic"}}
	pack = Pack.new(PackInMemory.new({"resources": [], "buildings": [], "items": [wand]}))
	for count: int in [1, 9, 0]:
		assert_eq(_reasons("wand", count), [FourXResult.ITEM_NOT_SUPPORTED])


func test_opens_what_gives_by_chance_as_often_as_the_server_does() -> void:
	base = BaseViews.state({"items": {"lucky-box": 10_000}})
	assert_eq(_reasons("lucky-box", 1), [])
	assert_eq(_reasons("lucky-box", 10_000), [])
	assert_eq(_reasons("lucky-box", 0), ["BAD_REQUEST"])
	assert_eq(_reasons("lucky-box", 10_001), ["BAD_REQUEST", "INSUFFICIENT_ITEMS"])


func test_a_perk_is_used_one_at_a_time() -> void:
	assert_eq(_reasons("builder", 1), [])
	assert_eq(_reasons("builder", 0), ["BAD_REQUEST"])
	assert_eq(_reasons("builder", 10_001), ["BAD_REQUEST", "INVALID_COUNT", "INSUFFICIENT_ITEMS"])

	var missing := _missing("builder", 4)
	assert_eq(missing.size(), 2)
	assert_eq([missing[0].reason, missing[0].id], ["INVALID_COUNT", "builder"])
	assert_eq([missing[0].needed, missing[0].available], [4, 1])
	assert_eq(missing[1].reason, "INSUFFICIENT_ITEMS")


## Here the group of the perk has the name of a crate.
func test_only_a_perk_takes_the_place_of_another() -> void:
	var perk := {"type": "perk", "seconds": 60, "group": "crate", "grants": {"marches": 1}}
	var crate := {"type": "resources", "amounts": {"food": 5}}
	var items := [{"id": "tent", "effect": perk}, {"id": "crate", "effect": crate}]
	var kinds := {"resources": [], "buildings": [], "items": items}
	var small_pack := Pack.new(PackInMemory.new(kinds))
	var with_tent := BaseViews.state({"perks": [BaseViews.perk("tent", -10, 50)]})

	assert_eq(ItemRules.perk_replaced_by(small_pack, with_tent, "tent", NOW_MS).item_id, "tent")
	assert_null(ItemRules.perk_replaced_by(small_pack, with_tent, "crate", NOW_MS))


## The engine looks for that before it counts them, so also when the base has none left.
func test_what_is_unlocked_can_not_be_unlocked_again() -> void:
	assert_eq(_reasons("plain-picture", 1), ["INSUFFICIENT_ITEMS"])
	var missing := ItemRules.missing(pack, base, "plain-picture", 2, null, NOW_MS, true)

	assert_eq(missing.size(), 3)
	assert_eq([missing[0].reason, missing[0].available], ["INVALID_COUNT", 1])
	assert_eq([missing[1].reason, missing[1].id], ["ALREADY_UNLOCKED", "plain-picture"])
	assert_eq(missing[2].reason, "INSUFFICIENT_ITEMS")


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
