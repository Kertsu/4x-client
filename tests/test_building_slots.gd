extends "support/client_test.gd"
## Several buildings of one kind: what a game asks, orders and hears about each of them, and what
## they do together.

var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	server.set_amount("wood", 1000)


func test_says_how_many_a_base_may_have() -> void:
	assert_eq(client.slots_of("farm"), 3)
	assert_eq(client.slots_of("hall"), 1, "the pack says nothing about it")
	assert_eq(client.slots_of("moat"), 0)


func test_answers_for_every_slot() -> void:
	server.set_level("farm", 2)
	server.set_level("farm", 1, 2)
	await client.sign_in()

	assert_eq([_level(0), _level(1), _level(2), _level(3), _level(-1)], [2, 0, 1, 0, 0])
	assert_eq(client.cost_of_upgrade("farm", 1).resources, {"wood": 10})
	assert_eq(client.cost_of_upgrade("farm", 2).resources, {"wood": 20})
	assert_eq(reasons(client.missing_for_upgrade("farm", 0)), ["PREREQUISITE_NOT_MET"])
	assert_eq(reasons(client.missing_for_upgrade("farm", 1)), [])


func test_the_first_slot_is_meant_when_none_is_named() -> void:
	server.set_level("farm", 1, 1)
	await client.sign_in()
	assert_eq(client.level_of("farm"), 1)
	assert_eq(client.cost_of_upgrade("farm").seconds, 30)
	assert_true((await client.upgrade("farm")).ok)

	assert_eq(client.builds()[0].slot, 0)
	var body: Dictionary = line.sent[-1].body
	assert_eq(body, {"buildingId": "farm", "slot": 0})
	assert_eq(reasons(client.missing_for_upgrade("farm")), ["ALREADY_QUEUED"])


func test_builds_in_a_slot_and_upgrades_another_at_the_same_time() -> void:
	await client.sign_in()
	assert_true((await client.upgrade("farm", 1)).ok)
	assert_eq(client.builds()[0].slot, 1)
	assert_eq(client.builds()[0].level, 1)
	assert_eq((await client.upgrade("farm", 1)).reason, "ALREADY_QUEUED")
	assert_true((await client.upgrade("farm", 0)).ok)

	clock.advance(10)
	assert_eq(finished(), ["farm #1 1"])
	assert_eq([_level(0), _level(1)], [1, 1])
	assert_eq(client.rate_of("food"), 7200.0)
	clock.advance(20)
	assert_eq(finished(), ["farm #1 1", "farm 2"])
	assert_eq(client.rate_of("food"), 10_800.0)


func test_a_slot_can_be_locked_at_first() -> void:
	await client.sign_in()
	var missing := client.missing_for_upgrade("farm", 2)
	assert_eq(reasons(missing), ["PREREQUISITE_NOT_MET"])
	assert_eq(missing[0].any_of[0].id, "hall")
	assert_eq((await client.upgrade("farm", 2)).reason, "PREREQUISITE_NOT_MET")

	server.set_level("hall", 2)
	assert_true((await client.upgrade("farm", 2)).ok)


func test_nobody_builds_in_a_slot_that_is_not_there() -> void:
	await client.sign_in()
	assert_eq((await client.upgrade("farm", 3)).reason, "UNKNOWN_SLOT")
	assert_eq((await client.upgrade("hall", 1)).reason, "UNKNOWN_SLOT")
	assert_eq((await client.upgrade("farm", -1)).reason, "BAD_REQUEST")
	assert_eq(client.builds(), [])


func test_everything_that_adds_up_counts_all_of_them() -> void:
	server.set_level("watchtower", 1)
	server.set_level("watchtower", 2, 1)
	server.set_level("farm", 1, 1)
	await client.sign_in()
	assert_eq(client.storage_of("planks"), 850.0)
	assert_eq(reasons(client.missing_for_training("lookout", 17)), [])
	assert_eq(reasons(client.missing_for_training("lookout", 18)), ["TRAINING_CAPACITY_EXCEEDED"])

	# Each level 2 brings another queue of both kinds.
	server.set_level("watchtower", 2)
	await client.train("lookout", 1)
	await client.train("lookout", 1)
	assert_eq(reasons(client.missing_for_training("lookout", 1)), [])
	await client.train("lookout", 1)
	assert_eq(reasons(client.missing_for_training("lookout", 1)), ["TRAINING_BUSY"])
	for building_id: String in ["storehouse", "barracks", "woodcutter"]:
		assert_eq(reasons(client.missing_for_upgrade("signpost")), [])
		await client.upgrade(building_id)
	assert_eq(reasons(client.missing_for_upgrade("signpost")), [])
	await client.upgrade("hall")
	assert_eq(reasons(client.missing_for_upgrade("signpost")), ["QUEUE_BUSY"])


## There is wood for one of the two.
func test_one_of_two_can_stop_alone() -> void:
	server.set_amount("wood", 0)
	server.set_level("woodcutter", 2)
	server.set_level("sawmill", 1, 0)
	server.set_level("sawmill", 1, 1)
	await client.sign_in()

	assert_eq(client.rate_of("wood"), 0.0)
	assert_eq(client.rate_of("planks"), 1800.0)


func test_tells_every_slot_once_when_several_end_together() -> void:
	server.set_level("hall", 2)
	await client.sign_in()
	for slot: int in [2, 1]:
		await client.upgrade("farm", slot)
	clock.advance(10)
	assert_eq(_sorted(finished()), ["farm #1 1", "farm #2 1"])

	clock.advance(600)
	assert_eq(finished().size(), 2)


func test_tells_every_slot_once_after_a_sleep() -> void:
	server.set_level("hall", 2)
	await client.sign_in()
	for slot: int in client.slots_of("farm"):
		await client.upgrade("farm", slot)
	let_phone_sleep(3600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)

	assert_eq(_sorted(finished()), ["farm #1 1", "farm #2 1", "farm 2"])
	clock.advance(60)
	assert_eq(finished().size(), 3)


func test_a_speed_up_ends_the_build_of_one_slot() -> void:
	server.set_items("speed-up", 5)
	server.set_level("farm", 1, 1)
	await client.sign_in()
	await client.upgrade("farm", 0)
	await client.upgrade("farm", 1)
	await client.use_item("speed-up", 5, client.builds()[1])
	assert_eq(client.time_left(client.builds()[0]), 30.0)
	assert_eq(client.time_left(client.builds()[1]), 10.0)

	server.set_items("speed-up", 5)
	await client.use_item("speed-up", 5, client.builds()[1])
	assert_eq(finished(), ["farm #1 2"])
	assert_eq([_level(0), _level(1)], [1, 2])
	clock.advance(60)
	assert_eq(finished(), ["farm #1 2", "farm 2"])


## The same building is being built in another slot all the while.
func test_tells_a_build_that_was_over_before_its_order_was_answered() -> void:
	await client.sign_in()
	await client.upgrade("farm", 0)
	line.lost_answers = 4
	@warning_ignore("missing_await")
	_keep_result(client.upgrade.bind("farm", 1))
	clock.advance(25)
	assert_true(results[0].ok)
	assert_eq(line.sent_to("/builds").size(), 6)
	assert_eq(finished(), ["farm #1 1"])

	clock.advance(60)
	assert_eq(finished(), ["farm #1 1", "farm 2"])


## The pack had four slots once, and the fourth is built.
func test_a_building_in_a_slot_the_pack_lost_still_counts() -> void:
	server.set_level("farm", 1, 3)
	await client.sign_in()
	assert_eq(client.slots_of("farm"), 3)
	assert_eq([_level(1), _level(2), _level(3)], [0, 0, 1])
	assert_eq(client.rate_of("food"), 7200.0)
	assert_eq(reasons(client.missing_for_upgrade("woodcutter")), [])
	assert_eq(reasons(client.missing_for_upgrade("farm", 3)), ["UNKNOWN_SLOT"])
	assert_eq(client.cost_of_upgrade("farm", 3).resources, {})

	server.set_level("woodcutter", 1)
	assert_true((await client.upgrade("woodcutter")).ok)
	assert_eq((await client.upgrade("farm", 3)).reason, "UNKNOWN_SLOT")


func test_a_fake_build_can_be_in_any_slot() -> void:
	server.set_level("farm", 2, 1)
	server.add_build("farm", 5, 1)
	server.add_build("farm", 5)
	await client.sign_in()
	clock.advance(5)

	assert_eq(_sorted(finished()), ["farm #1 3", "farm 2"])


func _level(slot: int) -> int:
	return client.level_of("farm", slot)


func _sorted(entries: Array[String]) -> Array[String]:
	var sorted := entries.duplicate()
	sorted.sort()
	return sorted


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
