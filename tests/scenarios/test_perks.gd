extends "scenario_test.gd"


func test_a_perk_works_for_its_time() -> void:
	await _start_with_items()
	await client.upgrade("farm")
	await client.upgrade("barracks")
	await _expect_refusal("upgrade", ["storehouse"], "QUEUE_BUSY")
	var result := await client.use_item("builder")
	assert_true(result.ok)
	assert_eq(client.items_of("builder"), 1)
	assert_eq(client.time_left(client.perks()[0]), 600.0)
	assert_true((await client.upgrade("storehouse")).ok)
	await _expect_refusal("upgrade", ["woodcutter"], "QUEUE_BUSY")

	await pass_time(599.9)
	assert_eq(client.perks().size(), 1)
	await pass_time(0.1)
	assert_eq(client.perks(), [])
	assert_eq(finished(), ["storehouse 1", "barracks 1", "farm 2", "builder is over"])
	await pass_time(60)
	assert_eq(finished().size(), 4)


## Jobs that are running when it ends go on.
func test_the_queues_of_a_perk_are_gone_when_it_ends() -> void:
	await _start_with_items()
	await client.upgrade("barracks")
	await pass_time(15)
	await client.use_item("foreman")
	await pass_time(45)
	for building_id: String in ["farm", "woodcutter", "storehouse"]:
		assert_true((await client.upgrade(building_id)).ok)
	for unit_count: int in [4, 5]:
		assert_true((await client.train("guard", unit_count)).ok)
	await pass_time(1)
	for research_id: String in ["archery", "logistics"]:
		assert_true((await client.research(research_id)).ok)

	await pass_time(14)
	assert_eq(client.perks(), [])
	assert_eq(finished(), ["barracks 1", "storehouse 1", "logistics 1", "foreman is over"])
	assert_eq(client.builds().size(), 2)
	assert_eq(client.trainings().size(), 2)
	await _expect_refusal("upgrade", ["sawmill"], "QUEUE_BUSY")
	await _expect_refusal("train", ["guard", 1], "TRAINING_BUSY")


func test_perks_of_a_group_take_each_others_place() -> void:
	await _start_with_items()
	await client.use_item("builder")
	await client.use_item("war-drum")
	await pass_time(20)
	assert_eq(client.perk_replaced_by("foreman").item_id, "builder")
	await client.use_item("foreman")
	assert_eq(_running(), ["war-drum", "foreman"])
	assert_eq(client.time_left(client.perks()[1]), 60.0)

	# The same one again starts over.
	await pass_time(50)
	await client.use_item("foreman")
	assert_eq(client.time_left(client.perks()[1]), 60.0)
	assert_eq(client.items_of("foreman"), 0)
	assert_eq(finished(), [])
	await pass_time(20)
	assert_eq(finished(), ["war-drum is over"])
	await client.use_item("builder")
	assert_eq(_running(), ["builder"])

	await pass_time(600)
	assert_eq(finished(), ["war-drum is over", "builder is over"])


func test_refuses_perks_for_the_reason_the_client_gives() -> void:
	await _start_with_items()
	await _expect_refusal("use_item", ["builder", 0], "BAD_REQUEST")
	await _expect_refusal("use_item", ["builder", 10_001], "BAD_REQUEST")
	await _expect_refusal("use_item", ["builder", 2], "INVALID_COUNT")
	await _expect_refusal("use_item", ["builder", 3], "INVALID_COUNT")
	await _expect_refusal("use_item", ["shield", 2], "INVALID_COUNT")
	await _expect_refusal("use_item", ["shield", 1], "INSUFFICIENT_ITEMS")
	assert_eq(client.items_of("builder"), 2)
	assert_eq(client.perks(), [])


## The engine doesn't look at a job that comes with an item that isn't for one.
func test_a_perk_leaves_the_job_it_was_given_alone() -> void:
	await _start_with_items()
	await client.upgrade("farm")
	var build := client.builds()[0]
	assert_true((await client.use_item("foreman", 1, build)).ok)

	assert_eq(client.time_left(build), 30.0)
	assert_eq(_running(), ["foreman"])


## Using one counts, and its end doesn't.
func test_quests_count_a_perk_that_is_used() -> void:
	await _start_with_items()
	await client.upgrade("storehouse")
	await pass_time(10)
	await client.use_item("war-drum")
	assert_eq(await _items_counted(), 1)

	await pass_time(90)
	assert_eq(finished(), ["storehouse 1", "war-drum is over"])
	assert_eq(await _items_counted(), 1)


func test_a_perk_whose_answer_got_lost_is_used_once() -> void:
	await _start_with_items()
	line.lost_answers = 1
	start(client.use_item.bind("builder"))
	await pass_time(1)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/use").size(), 2)
	assert_eq(client.items_of("builder"), 1)
	assert_eq(client.time_left(client.perks()[0]), 599.0)


func test_a_perk_that_ends_during_a_sleep_is_told_once() -> void:
	await _start_with_items()
	await client.use_item("foreman")
	await sleep_days(1)
	assert_eq(client.perks(), [])
	assert_eq(finished(), ["foreman is over"])

	await client.use_item("foreman")
	skip(60)
	await client.use_item("builder")
	assert_eq(_running(), ["builder"])
	assert_eq(finished(), ["foreman is over", "foreman is over"])


## How far the player is with the step of a quest that counts items.
func _items_counted() -> int:
	client.quests.is_known()
	await pass_time(0)
	for quest: FourXQuest in client.quests.all():
		if quest.id == "works":
			return quest.steps[1].progress

	return -1


func _running() -> Array[String]:
	var item_ids: Array[String] = []
	for perk: FourXPerk in client.perks():
		item_ids.append(perk.item_id)
	return item_ids
