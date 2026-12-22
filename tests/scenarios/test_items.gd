extends "scenario_test.gd"


func test_opens_crates() -> void:
	await _start_with_items()
	assert_eq(client.items_of("food-crate"), 5)
	var result := await client.use_item("food-crate")
	assert_true(result.ok)
	assert_eq(client.amount_of("food"), 450)
	assert_eq(client.amount_of("planks"), 12)

	# The half of a plank from the first one counts too. 350 food finds no room.
	await client.use_item("food-crate", 3)
	assert_eq(client.items_of("food-crate"), 1)
	assert_eq(client.amount_of("food"), 1000)
	assert_eq(client.amount_of("planks"), 50)

	await pass_time(60)
	await client.use_item("food-crate")
	assert_eq(client.items_of("food-crate"), 0)
	assert_eq(client.amount_of("food"), 1000)
	assert_eq(client.amount_of("planks"), 62)


func test_speeds_up_a_build() -> void:
	await _start_with_items()
	await client.upgrade("farm")
	var build := client.builds()[0]
	await pass_time(3.5)
	assert_true((await client.use_item("speed-up", 2, build)).ok)
	assert_eq(client.time_left(build), 18.5)
	assert_true((await client.use_item("build-speed-up", 1, build)).ok)
	assert_eq(client.time_left(build), 8.5)

	await pass_time(8.4)
	assert_eq(finished(), [])
	await pass_time(0.1)
	assert_eq(finished(), ["farm 2"])
	await pass_time(60)
	assert_eq(finished(), ["farm 2"])
	# 12 s at 1 food a second and 60 s at 2.
	assert_eq(client.amount_of("food"), 282)


func test_speeds_up_research() -> void:
	await _start_with_items()
	await client.research("logistics")
	var research := client.researches()[0]
	await _expect_refusal("use_item", ["build-speed-up", 1, research], "INVALID_TARGET")
	assert_true((await client.use_item("speed-up", 1, research)).ok)
	assert_eq(client.time_left(research), 6.0)

	line.lost_answers = 1
	start(client.use_item.bind("speed-up", 2, research))
	await pass_time(1)
	assert_true(results[0].ok)
	assert_eq(finished(), ["logistics 1"])
	assert_eq(client.items_of("speed-up"), 2)
	await _expect_refusal("use_item", ["speed-up", 1, research], "INVALID_TARGET")

	# The level is there at once, with its second queue.
	await client.research("archery")
	await _expect_refusal("research", ["logistics"], "PREREQUISITE_NOT_MET")
	await client.use_item("speed-up", 2, client.researches()[0])
	await pass_time(51.9)
	assert_eq(finished(), ["logistics 1"])
	await pass_time(0.1)
	assert_eq(finished(), ["logistics 1", "archery 1"])
	await pass_time(60)
	assert_eq(finished().size(), 2)


func test_ends_jobs_at_once_with_more_than_they_need() -> void:
	await _start_with_items()
	await client.upgrade("barracks")
	await client.upgrade("farm")
	await client.use_item("speed-up", 5, client.builds()[0])
	assert_eq(finished(), ["barracks 1"])
	assert_eq(client.items_of("speed-up"), 0)
	assert_eq(client.time_left(client.builds()[0]), 30.0)

	await client.train("guard", 4)
	await client.use_item("training-speed-up", 2, client.trainings()[0])
	assert_eq(finished(), ["barracks 1", "4 guard"])
	assert_eq(client.units_of("guard"), 4)
	await client.use_item("build-speed-up", 3, client.builds()[0])
	assert_eq(finished(), ["barracks 1", "4 guard", "farm 2"])
	assert_eq(client.rate_of("food"), 7200.0)

	await pass_time(60)
	assert_eq(finished().size(), 3)


func test_refuses_items_for_the_reason_the_client_gives() -> void:
	await _start_with_items()
	await _expect_refusal("use_item", ["food-crate", 0], "BAD_REQUEST")
	await _expect_refusal("use_item", ["food-crate", 10_001], "BAD_REQUEST")
	await _expect_refusal("use_item", ["wand", 10_001], "BAD_REQUEST")
	await _expect_refusal("use_item", ["wand", 1], "UNKNOWN_ITEM")
	await _expect_refusal("use_item", ["wand/of ice", 1], "UNKNOWN_ITEM")
	await _expect_refusal("use_item", ["food-crate", 6], "INSUFFICIENT_ITEMS")
	await _expect_refusal("use_item", ["permit", 1], "INSUFFICIENT_ITEMS")
	await _expect_refusal("use_item", ["speed-up", 6], "INSUFFICIENT_ITEMS")
	await _expect_refusal("use_item", ["speed-up", 1], "INVALID_TARGET")

	await client.upgrade("barracks")
	var build := client.builds()[0]
	await _expect_refusal("use_item", ["training-speed-up", 1, build], "INVALID_TARGET")
	await pass_time(15)
	await _expect_refusal("use_item", ["speed-up", 1, build], "INVALID_TARGET")
	assert_eq(client.items_of("speed-up"), 5)
	assert_eq(client.items_of("training-speed-up"), 5)
	assert_eq(client.items_of("food-crate"), 5)


## The phone slept and hasn't heard yet that the job is over.
func test_a_speed_up_for_a_job_that_has_just_ended_is_not_spent() -> void:
	await _start_with_items()
	await client.upgrade("storehouse")
	skip(10)
	var build := client.builds()[0]
	assert_eq(reasons(client.missing_for_item("speed-up", 1, build)), [])

	var result := await client.use_item("speed-up", 1, build)
	assert_eq(result.reason, "INVALID_TARGET")
	await until_answered()
	assert_eq(client.items_of("speed-up"), 5)
	assert_eq(finished(), ["storehouse 1"])


func test_a_speed_up_whose_answer_got_lost_is_spent_once() -> void:
	await _start_with_items()
	await client.upgrade("farm")
	await client.upgrade("storehouse")
	line.lost_answers = 1
	start(client.use_item.bind("speed-up", 2, client.builds()[0]))
	await pass_time(1)
	assert_true(results[0].ok)
	assert_eq(client.items_of("speed-up"), 3)
	assert_eq(client.time_left(client.builds()[0]), 21.0)

	line.lost_answers = 1
	start(client.use_item.bind("build-speed-up", 1, client.builds()[1]))
	await pass_time(1)
	assert_true(results[1].ok)
	assert_eq(line.sent_to("/use").size(), 4)
	assert_eq(client.items_of("build-speed-up"), 4)
	assert_eq(finished(), ["storehouse 1"])
	await pass_time(60)
	assert_eq(finished(), ["storehouse 1", "farm 2"])
