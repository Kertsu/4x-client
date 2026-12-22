@abstract
extends "two_player_scenarios.gd"
## What a base does with several buildings of one kind, for the fake server and the real engine like
## all scenarios.


## Two of them end at the same moment.
func test_builds_several_of_one_kind() -> void:
	await client.sign_in()
	await client.upgrade("farm", 1)
	assert_eq(client.builds()[0].slot, 1)
	var second := await client.upgrade("farm")
	assert_true(second.ok)
	await pass_time(10)
	assert_eq(finished(), ["farm #1 1"])
	assert_eq(client.rate_of("food"), 7200.0)

	await client.upgrade("hall")
	await pass_time(10)
	await client.upgrade("farm", 2)
	await pass_time(10)
	assert_eq(finished().size(), 4)
	assert_has(finished(), "farm 2")
	assert_has(finished(), "farm #2 1")
	assert_eq(client.rate_of("food"), 14_400.0)
	await pass_time(60)
	assert_eq(finished().size(), 4)


## The client always says which one it means, also of a building that has one.
func test_the_first_slot_of_every_building_can_be_named() -> void:
	await client.sign_in()
	for building_id: String in client.building_ids():
		var result := await client.upgrade(building_id, 0)
		assert_does_not_have(["SLOT_REQUIRED", "UNKNOWN_SLOT", "BAD_REQUEST"], result.reason)
		await pass_time(60)


func test_upgrades_that_need_several_of_one_kind() -> void:
	await client.sign_in()
	await client.upgrade("woodcutter")
	await client.upgrade("signpost")
	await pass_time(60)
	await _expect_refusal("upgrade", ["woodcutter"], "PREREQUISITE_NOT_MET")
	await _expect_refusal("upgrade", ["watchtower", 1], "PREREQUISITE_NOT_MET")
	await client.upgrade("farm", 1)
	await pass_time(10)
	assert_true((await client.upgrade("woodcutter")).ok)
	assert_true((await client.upgrade("watchtower", 1)).ok)

	# The one that rises counts too, with the level it has.
	await pass_time(20)
	await client.upgrade("farm", 1)
	await pass_time(30)
	await _expect_refusal("upgrade", ["farm", 1], "PREREQUISITE_NOT_MET")
	await client.upgrade("farm", 0)
	await _expect_refusal("upgrade", ["farm", 1], "PREREQUISITE_NOT_MET")
	await pass_time(30)
	assert_true((await client.upgrade("farm", 1)).ok)
	await pass_time(40)
	assert_eq([client.level_of("farm", 0), client.level_of("farm", 1)], [2, 3])


func test_refuses_slots_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _expect_refusal("upgrade", ["farm", 3], "UNKNOWN_SLOT")
	await _expect_refusal("upgrade", ["hall", 1], "UNKNOWN_SLOT")
	await _expect_refusal("upgrade", ["moon", 1], "UNKNOWN_BUILDING")
	await _expect_refusal("upgrade", ["farm", -1], "BAD_REQUEST")
	await _expect_refusal("upgrade", ["moon", -1], "BAD_REQUEST")
	await _expect_refusal("upgrade", ["farm", 2], "PREREQUISITE_NOT_MET")
	await _expect_refusal("upgrade", ["watchtower", 1], "PREREQUISITE_NOT_MET")

	await client.upgrade("sawmill", 1)
	await _expect_refusal("upgrade", ["sawmill", 1], "ALREADY_QUEUED")
	await client.upgrade("farm", 1)
	await _expect_refusal("upgrade", ["farm", 1], "QUEUE_BUSY")
	await _expect_refusal("upgrade", ["farm", 3], "UNKNOWN_SLOT")
	await pass_time(20)
	await _expect_refusal("upgrade", ["sawmill", 1], "MAX_LEVEL_REACHED")
	await pass_time(3600)
	await _expect_refusal("upgrade", ["sawmill", 0], "INSUFFICIENT_RESOURCES")


## The woodcutter brings enough for one of the two sawmills.
func test_one_of_two_buildings_stops_when_there_is_too_little_for_both() -> void:
	await client.sign_in()
	await client.upgrade("woodcutter")
	await client.upgrade("farm", 1)
	await pass_time(60)
	await client.upgrade("woodcutter")
	await pass_time(20)
	await client.upgrade("sawmill", 0)
	await client.upgrade("sawmill", 1)
	await pass_time(20)
	assert_eq(client.rate_of("wood"), -3600.0)
	assert_eq(client.rate_of("planks"), 3600.0)

	await pass_time(600)
	assert_eq(client.amount_of("wood"), 0)
	assert_eq(client.rate_of("planks"), 1800.0)


func test_trains_in_several_buildings_of_one_kind() -> void:
	await client.sign_in()
	await client.upgrade("signpost")
	await client.upgrade("watchtower")
	await pass_time(5)
	await _expect_refusal("train", ["lookout", 1], "PREREQUISITE_NOT_MET")
	await client.upgrade("farm", 1)
	await pass_time(10)
	await _expect_refusal("train", ["lookout", 6], "TRAINING_CAPACITY_EXCEEDED")
	await client.upgrade("watchtower", 1)
	await pass_time(5)
	assert_eq(client.storage_of("planks"), 700.0)
	await _expect_refusal("train", ["lookout", 11], "TRAINING_CAPACITY_EXCEEDED")
	assert_true((await client.train("lookout", 10)).ok)
	await _expect_refusal("train", ["lookout", 1], "TRAINING_BUSY")

	# Level 2 trains 12 and brings a queue of each kind, and level 3 trains any number.
	await client.upgrade("watchtower", 0)
	await client.upgrade("watchtower", 1)
	await pass_time(10)
	await client.train("lookout", 24)
	await client.train("lookout", 1)
	await client.train("lookout", 1)
	await _expect_refusal("train", ["lookout", 25], "TRAINING_BUSY")
	await client.upgrade("farm", 0)
	await client.upgrade("farm", 1)
	await client.upgrade("storehouse")
	var fourth := await client.upgrade("watchtower", 1)
	assert_true(fourth.ok)
	await pass_time(30)
	assert_true((await client.train("lookout", 60)).ok)
	assert_eq(client.units_of("lookout"), 36)


func test_research_that_needs_several_of_one_kind() -> void:
	await client.sign_in()
	await client.research("logistics")
	await pass_time(10)
	await client.research("archery")
	await client.upgrade("hall")
	await client.upgrade("farm", 1)
	await pass_time(60)
	await client.research("fletching")
	await pass_time(15)
	await _expect_refusal("research", ["fletching"], "PREREQUISITE_NOT_MET")
	await client.upgrade("farm", 2)
	await pass_time(10)
	assert_true((await client.research("fletching")).ok)


func test_a_slot_that_was_built_before_its_order_was_answered() -> void:
	await client.sign_in()
	await client.upgrade("farm")
	line.lost_answers = 4
	start(client.upgrade.bind("farm", 1))
	await pass_time(60)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/builds").size(), 6)
	assert_eq(finished(), ["farm #1 1", "farm 2"])


func test_a_phone_that_slept_while_several_of_one_kind_were_built() -> void:
	await client.sign_in()
	await client.upgrade("hall")
	await pass_time(10)
	for slot: int in client.slots_of("farm"):
		await client.upgrade("farm", slot)
	clock.sleep(100)
	skip(100)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()

	assert_eq(finished().size(), 4)
	for news_of_one: String in ["farm 2", "farm #1 1", "farm #2 1"]:
		assert_has(finished(), news_of_one)
	await pass_time(60)
	assert_eq(finished().size(), 4)


func test_speeds_up_one_of_several_of_one_kind() -> void:
	await _start_with_items()
	await client.upgrade("farm", 1)
	await client.upgrade("farm", 0)
	await client.use_item("build-speed-up", 1, client.builds()[0])
	assert_eq(finished(), ["farm #1 1"])
	assert_eq(client.time_left(client.builds()[0]), 30.0)

	await client.upgrade("farm", 1)
	await client.use_item("build-speed-up", 3, client.builds()[1])
	assert_eq(finished(), ["farm #1 1", "farm #1 2"])
	assert_eq(client.time_left(client.builds()[0]), 30.0)
	await pass_time(60)
	assert_eq(finished(), ["farm #1 1", "farm #1 2", "farm 2"])
