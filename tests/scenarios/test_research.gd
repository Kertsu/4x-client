extends "scenario_test.gd"


func test_researches_two_levels() -> void:
	await client.sign_in()
	var result := await client.research("logistics")
	assert_true(result.ok)
	assert_eq(client.amount_of("wood"), 270)
	assert_eq(client.researches()[0].level, 1)
	assert_eq(client.time_left(client.researches()[0]), 10.0)

	await pass_time(9.9)
	assert_eq(finished(), [])
	await pass_time(0.1)
	assert_eq(finished(), ["logistics 1"])
	assert_eq(client.research_level_of("logistics"), 1)

	await client.research("archery")
	await pass_time(60)
	await client.research("logistics")
	await pass_time(30)
	assert_eq(finished(), ["logistics 1", "archery 1", "logistics 2"])
	assert_eq(client.research_level_of("logistics"), 2)


## Only the level it has now gives queues, not the ones before it.
func test_research_lets_more_run_at_once() -> void:
	await client.sign_in()
	await client.research("logistics")
	await _expect_refusal("research", ["archery"], "RESEARCH_BUSY")
	await pass_time(10)
	await client.research("archery")
	await client.research("counting")
	assert_eq(client.researches().size(), 1)

	await pass_time(60)
	await client.research("logistics")
	await client.research("fletching")
	assert_eq(client.researches().size(), 2)
	await pass_time(30)
	await client.upgrade("farm")
	await client.upgrade("woodcutter")
	var third := await client.upgrade("storehouse")
	assert_true(third.ok)


func test_a_building_lets_more_research_run_at_once() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	await pass_time(10)
	await client.upgrade("storehouse")
	await pass_time(20)
	await client.research("archery")
	var second := await client.research("logistics")

	assert_true(second.ok)
	assert_eq(client.researches().size(), 2)


func test_research_that_takes_no_time() -> void:
	await client.sign_in()
	await client.research("counting")

	assert_eq(finished(), ["counting 1"])
	assert_eq(client.research_level_of("counting"), 1)
	assert_eq(client.researches(), [])


## Without a connection the client counts it as done by itself, and the engine agrees later.
func test_research_that_ended_meets_what_requires_it() -> void:
	await client.sign_in()
	await client.research("archery")
	await client.upgrade("barracks")
	await pass_time(30)
	assert_eq(client.missing_for_training("archer", 1).size(), 3)
	line.is_cut = true
	await pass_time(30)
	assert_eq(finished(), ["barracks 1", "archery 1"])
	assert_eq(reasons(client.missing_for_research("logistics")), [])
	assert_eq(
		reasons(client.missing_for_training("archer", 1)),
		["PREREQUISITE_NOT_MET", "INSUFFICIENT_ITEMS"]
	)

	line.is_cut = false
	await pass_time(15)
	await _expect_refusal("research", ["archery"], "INSUFFICIENT_ITEMS")
	await _expect_refusal("research", ["fletching"], "PREREQUISITE_NOT_MET")
	assert_eq(finished(), ["barracks 1", "archery 1"])


func test_refuses_research_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _expect_refusal("research", ["alchemy"], "UNKNOWN_RESEARCH")
	await _expect_refusal("research", ["fletching"], "PREREQUISITE_NOT_MET")
	await client.research("counting")
	await _expect_refusal("research", ["counting"], "MAX_LEVEL_REACHED")

	await client.research("logistics")
	await _expect_refusal("research", ["logistics"], "RESEARCH_BUSY")
	await pass_time(10)
	await client.research("archery")
	await _expect_refusal("research", ["archery"], "ALREADY_QUEUED")
	await pass_time(60)
	await _expect_refusal("research", ["archery"], "PREREQUISITE_NOT_MET")

	await client.upgrade("barracks")
	await pass_time(15)
	await client.train("guard", 10)
	await _expect_refusal("research", ["archery"], "INSUFFICIENT_RESOURCES")
	await pass_time(60)
	await _expect_refusal("research", ["archery"], "INSUFFICIENT_ITEMS")


func test_research_that_was_over_before_its_order_was_answered() -> void:
	await client.sign_in()
	await until_answered()
	line.lost_answers = 4
	start(client.research.bind("logistics"))
	await pass_time(60)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/research").size(), 5)
	assert_eq(finished(), ["logistics 1"])
	assert_eq(client.research_level_of("logistics"), 1)


func test_a_phone_that_slept_while_research_ended() -> void:
	await client.sign_in()
	await client.research("logistics")
	await client.upgrade("farm")
	await pass_time(5)
	clock.sleep(100)
	skip(100)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()

	assert_eq(finished(), ["logistics 1", "farm 2"])
	assert_eq(client.research_level_of("logistics"), 1)
	await pass_time(60)
	assert_eq(finished().size(), 2)
