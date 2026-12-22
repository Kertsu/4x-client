extends "scenario_test.gd"


func test_upgrades_a_building() -> void:
	await client.sign_in()
	var result := await client.upgrade("farm")
	assert_true(result.ok)
	assert_eq(client.amount_of("wood"), 280)
	assert_eq(client.builds()[0].level, 2)
	assert_eq(client.time_left(client.builds()[0]), 30.0)

	await pass_time(29.9)
	assert_eq(finished(), [])
	await pass_time(0.1)
	assert_eq(finished(), ["farm 2"])
	assert_eq(client.level_of("farm"), 2)
	assert_eq(client.rate_of("food"), 7200.0)

	await pass_time(10)
	assert_eq(client.amount_of("food"), 150)
	assert_eq(finished(), ["farm 2"])


func test_builds_two_at_once_and_more_with_a_better_hall() -> void:
	await client.sign_in()
	await client.upgrade("hall")
	await client.upgrade("storehouse")
	await _expect_refusal("upgrade", ["signpost"], "QUEUE_BUSY")

	await pass_time(10)
	assert_eq(finished().size(), 2)
	await client.upgrade("farm")
	await client.upgrade("storehouse")
	var third := await client.upgrade("woodcutter")
	assert_true(third.ok)
	assert_eq(client.builds().size(), 3)

	await pass_time(60)
	assert_eq(finished().slice(2), ["storehouse 2", "farm 2", "woodcutter 1"])


func test_a_build_that_takes_no_time() -> void:
	await client.sign_in()
	await client.upgrade("signpost")

	assert_eq(finished(), ["signpost 1"])
	assert_eq(client.level_of("signpost"), 1)
	assert_eq(client.builds(), [])


func test_refuses_upgrades_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _expect_refusal("upgrade", ["moon"], "UNKNOWN_BUILDING")
	await _expect_refusal("upgrade", ["monument"], "INSUFFICIENT_ITEMS")
	await client.upgrade("barracks")
	await _expect_refusal("upgrade", ["barracks"], "ALREADY_QUEUED")

	await client.upgrade("signpost")
	await _expect_refusal("upgrade", ["signpost"], "MAX_LEVEL_REACHED")
	await pass_time(15)
	await _expect_refusal("upgrade", ["barracks"], "PREREQUISITE_NOT_MET")

	# 240 wood left.
	await client.upgrade("hall")
	await client.upgrade("storehouse")
	await pass_time(10)
	await client.upgrade("storehouse")
	await client.upgrade("sawmill")
	await _expect_refusal("upgrade", ["barracks"], "INSUFFICIENT_RESOURCES")
