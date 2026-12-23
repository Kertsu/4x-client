extends "scenario_test.gd"
## Items that give something by chance. They play with a pack of their own, which has these.


func pack_folder() -> String:
	return "res://tests/content_with_drops"


func test_opens_one_and_says_what_was_in_it() -> void:
	await _start_with_items()
	# The table has 1 for the treasure, 2 for eggs, 6 for dust and 1 for nothing.
	await fix_rolls([0, 1, 2, 3, 8, 9])
	assert_eq(await _open("golden-egg"), [{"treasure": 1}, {"gems": 7}, {"crown": 1}])
	assert_eq(await _open("golden-egg"), [{"eggs": 1}, {}, {"silver-egg": 2, "crown": 1}])
	assert_eq(await _open("golden-egg"), [{"eggs": 1}, {}, {"silver-egg": 2, "crown": 1}])
	assert_eq(await _open("golden-egg"), [{"dust": 1}, {"food": 300}, {}])
	assert_eq(await _open("golden-egg"), [{"dust": 1}, {"food": 300}, {}])
	assert_eq(await _open("golden-egg"), [{"nothing": 1}, {}, {}])

	assert_eq(client.items_of("golden-egg"), 14)
	assert_eq(client.items_of("crown"), 3)
	assert_eq(client.amount_of("gems"), 7)
	assert_eq(client.amount_of("food"), 700)


func test_opens_several_at_once_and_adds_up_what_was_in_them() -> void:
	await _start_with_items()
	await fix_rolls([9, 4, 1, 0, 9, 2, 5])
	assert_eq(
		await _open("golden-egg", 7),
		[
			{"treasure": 1, "eggs": 2, "dust": 2, "nothing": 2},
			{"gems": 7, "food": 600},
			{"crown": 3, "silver-egg": 4},
		]
	)
	assert_eq(client.items_of("golden-egg"), 13)
	assert_eq(client.items_of("silver-egg"), 4, "they aren't opened by themselves")

	# This table hides its chances, and still says what came up.
	assert_eq(await _open("silver-egg", 4), [{"feather": 4}, {"food": 20}, {}])
	assert_eq(client.items_of("silver-egg"), 0)


func test_a_full_store_takes_only_a_part() -> void:
	await _start_with_items()
	await fix_rolls([3, 3, 3])
	assert_eq(await _open("golden-egg", 2), [{"dust": 2}, {"food": 600}, {}])
	# It makes one in 4 seconds, so half of one is there and there is room for 299.5.
	await pass_time(2)
	assert_eq(await _open("golden-egg"), [{"dust": 1}, {"food": 299}, {}])
	assert_eq(client.amount_of("food"), 1000)

	await fix_rolls([3, 0])
	assert_eq(await _open("golden-egg"), [{"dust": 1}, {}, {}])
	assert_eq(await _open("golden-egg"), [{"treasure": 1}, {"gems": 7}, {"crown": 1}])


## Sent again, it shows the base as it is by then, and what came up the first time.
func test_nothing_is_rolled_twice_when_the_answer_gets_lost() -> void:
	await _start_with_items()
	await fix_rolls([0, 3, 9, 1])
	line.lost_answers = 2
	start(client.use_item.bind("golden-egg", 2))
	await pass_time(8)
	assert_eq(line.sent_to("/use").size(), 3)
	assert_eq(
		_read(results[0]), [{"treasure": 1, "dust": 1}, {"gems": 7, "food": 300}, {"crown": 1}]
	)
	assert_eq(client.items_of("golden-egg"), 18)
	assert_eq(client.items_of("crown"), 1)
	assert_eq(client.amount_of("gems"), 7)
	# It makes one in 4 seconds, and the answer had the base at 3 seconds, rounded down.
	assert_eq(client.amount_of("food"), 401)

	assert_eq(
		await _open("golden-egg", 2), [{"eggs": 1, "nothing": 1}, {}, {"silver-egg": 2, "crown": 1}]
	)


func test_every_item_has_a_count_of_its_own_until_the_guarantee() -> void:
	await _start_with_items()
	# 2 for the star, 90 for the blank, 3 for the moon and 5 for the penny.
	await fix_rolls([2, 95, 91])
	assert_eq(await _open("red-ticket", 3), [{"blank": 2, "penny": 1}, {"gems": 1}, {}])
	await fix_rolls([50])
	assert_eq(await _open("blue-ticket"), [{"blank": 1}, {}, {}])

	# The fourth picks between the star and the moon, by their 2 and 3.
	await fix_rolls([2])
	assert_eq(await _open("red-ticket"), [{"moon": 1}, {"gems": 10}, {}])
	await fix_rolls([4, 4, 4, 1])
	assert_eq(await _open("red-ticket", 4), [{"star": 1, "blank": 3}, {"gems": 100}, {}])

	# One that comes up by chance starts the count again, also in the middle.
	await fix_rolls([4, 94, 4, 4, 4, 4])
	assert_eq(await _open("blue-ticket", 6), [{"blank": 4, "moon": 2}, {"gems": 20}, {}])
	await fix_rolls([4, 4, 4, 0])
	assert_eq(await _open("blue-ticket", 4), [{"star": 1, "blank": 3}, {"gems": 100}, {}])


func test_items_can_share_the_count_until_the_guarantee() -> void:
	await _start_with_items()
	# 9 for the rust and 1 for the jewel. Only a roll that is due gives the jewel for a 0.
	await fix_rolls([5, 8, 0, 1])
	assert_eq(await _open("iron-key"), [{"rust": 1}, {}, {}])
	assert_eq(await _open("copper-key"), [{"rust": 1}, {}, {}])
	assert_eq(await _open("iron-key"), [{"jewel": 1}, {}, {"crown": 1}])
	assert_eq(await _open("iron-key"), [{"rust": 1}, {}, {}])

	# The last of these is due, whatever comes up before.
	await fix_rolls([1, 0, 1, 1, 0])
	assert_eq(await _open("copper-key", 5), [{"jewel": 2, "rust": 3}, {}, {"crown": 2}])


func test_refuses_drops_for_the_reason_the_client_gives() -> void:
	await _start_with_items()
	await fix_rolls([5, 5])
	await client.use_item("iron-key", 2)
	await _expect_refusal("use_item", ["iron-key", 19], "INSUFFICIENT_ITEMS")
	await _expect_refusal("use_item", ["iron-key", 0], "BAD_REQUEST")
	await _expect_refusal("use_item", ["pebble", 10_001], "BAD_REQUEST")
	await _expect_refusal("use_item", ["silver-egg", 1], "INSUFFICIENT_ITEMS")
	assert_eq(client.items_of("iron-key"), 18)
	assert_eq(client.items_of("pebble"), 10_002)

	await fix_rolls([0])
	assert_eq(await _open("iron-key"), [{"jewel": 1}, {}, {"crown": 1}])


func test_opens_ten_thousand_at_once() -> void:
	await _start_with_items()
	assert_eq(await _open("pebble", 10_000), [{"stone": 10_000}, {"gems": 30_000}, {}])
	assert_eq(client.items_of("pebble"), 2)
	assert_eq(client.amount_of("gems"), 30_000)


func test_quests_and_events_count_what_was_opened() -> void:
	await client.sign_in()
	await add_event("egg-hunt", 0)
	await client.daily_reward.claim()
	await fix_rolls([9, 9, 9, 9])
	await client.use_item("golden-egg", 3)
	await client.use_item("golden-egg")
	client.quests.is_known()
	client.events.is_known()
	client.reports.is_known()
	await pass_time(1)

	assert_eq(client.quests.all()[0].steps[0].progress, 4)
	assert_eq(client.events.all()[0].points, 40)
	assert_eq(client.reports.all().size(), 1, "only the daily reward has one")


## What came up, and what of it the base got.
func _open(item_id: String, count: int = 1) -> Array[Dictionary]:
	return _read(await client.use_item(item_id, count))


func _read(result: FourXResult) -> Array[Dictionary]:
	assert_true(result.ok, result.reason)
	var opening: FourXOpening = result
	assert_eq(opening.debt_paid, {})
	return [opening.entries, opening.reward.resources, opening.reward.items]
