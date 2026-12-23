extends "support/client_test.gd"
## Perks: using them, what they grant for how long, what takes their place, and what is told.
##
## The base starts with two queues for builds. `builder` adds one for ten minutes and `foreman` two
## for one minute, and only one of them works at a time.

var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	server.set_level("barracks", 1)
	server.set_amount("wood", 1000)
	for item_id: String in ["builder", "foreman", "shield", "war-drum", "speed-up"]:
		server.set_items(item_id, 3)
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_shows_what_a_perk_does() -> void:
	var builder := client.find_item("builder")

	assert_true(builder.is_supported())
	assert_eq(builder.effect, FourXItem.PERK)
	assert_eq(builder.seconds, 600)
	assert_eq(builder.grants, {"buildQueues": 1})
	assert_eq(builder.group, client.find_item("foreman").group)
	assert_eq(client.find_item("shield").grants, {"shield": 1})
	assert_eq(client.find_item("war-drum").grants, {})


func test_a_perk_works_for_its_time() -> void:
	assert_eq(_missing("builder"), [])
	var result := await client.use_item("builder")

	assert_true(result.ok)
	assert_eq(client.items_of("builder"), 2)
	assert_eq(_running(), ["builder"])
	var perk := client.perks()[0]
	assert_eq(client.time_left(perk), 600.0)
	assert_eq(news, ["changed"])

	clock.advance(599)
	assert_eq(client.time_left(perk), 1.0)
	assert_eq(finished(), [])
	clock.advance(1)
	assert_eq(client.time_left(perk), 0.0)
	assert_eq(_running(), [])
	assert_eq(finished(), ["builder is over"])
	clock.advance(700)
	assert_eq(finished(), ["builder is over"])


## A game can use one that only gives what the client doesn't show.
func test_uses_a_perk_that_only_helps_in_fights() -> void:
	assert_true((await client.use_item("war-drum")).ok)
	clock.advance(90)

	assert_eq(finished(), ["war-drum is over"])


func test_what_a_perk_grants_counts_at_once() -> void:
	await client.upgrade("farm")
	await client.upgrade("woodcutter")
	assert_eq(_limits_of("barracks"), [2, 2])
	await client.use_item("builder")
	assert_eq(_limits_of("barracks"), [])

	assert_true((await client.upgrade("sawmill")).ok)
	assert_eq(_limits_of("barracks"), [3, 3])


## The client knows by itself when the perk ends. The storehouse is done at the same moment.
func test_queues_are_right_without_a_connection_and_jobs_go_on() -> void:
	await client.use_item("foreman")
	clock.advance(50)
	for building_id: String in ["farm", "woodcutter", "sawmill", "storehouse"]:
		assert_true((await client.upgrade(building_id)).ok)
	line.is_cut = true
	clock.advance(9.9)
	assert_eq(_limits_of("barracks"), [4, 4])

	clock.advance(0.1)
	assert_eq(_limits_of("barracks"), [3, 2])
	line.is_cut = false
	clock.advance(5)
	assert_eq(_limits_of("barracks"), [3, 2])
	clock.advance(45)
	assert_eq(
		finished(), ["storehouse 1", "foreman is over", "sawmill 1", "farm 2", "woodcutter 1"]
	)


func test_a_perk_counts_for_training_and_research_too() -> void:
	await client.use_item("foreman")
	clock.advance(50)
	await client.train("guard", 5)
	assert_eq(reasons(client.missing_for_training("guard", 1)), [])
	await client.research("archery")
	assert_eq(reasons(client.missing_for_research("logistics")), [])

	line.is_cut = true
	clock.advance(10)
	assert_eq(_limits(client.missing_for_training("guard", 1)), [1, 1])
	assert_eq(_limits(client.missing_for_research("logistics")), [1, 1])


func test_using_a_perk_again_starts_it_anew() -> void:
	await client.use_item("builder")
	var first := client.perks()[0]
	clock.advance(500)
	news.clear()
	await client.use_item("builder")

	assert_eq(_running(), ["builder"])
	assert_eq(client.time_left(client.perks()[0]), 600.0, "it doesn't get longer")
	assert_eq(client.time_left(first), 600.0, "also for the one from before")
	assert_eq(news, ["changed"])
	assert_eq(await _start_builds(), 3, "it doesn't add up")
	clock.advance(599)
	assert_does_not_have(finished(), "builder is over")
	clock.advance(1)
	assert_eq(finished().count("builder is over"), 1)


## The old one ends while the answer is on its way. By then the server has started the new one.
func test_a_perk_that_is_used_again_in_its_last_moment_is_not_told() -> void:
	await client.use_item("builder")
	clock.advance(599.7)
	line.seconds_back = 0.5
	_use("builder")
	clock.advance(0.4)
	assert_eq(finished(), [])
	clock.advance(0.1)
	assert_true(results[0].ok)
	assert_eq(client.time_left(client.perks()[0]), 599.5)

	line.seconds_back = 0.0
	clock.advance(599.4)
	assert_eq(finished(), [])
	clock.advance(0.1)
	assert_eq(finished(), ["builder is over"])


func test_the_end_of_a_perk_waits_only_for_its_own_group() -> void:
	await client.use_item("foreman")
	clock.advance(59.7)
	line.seconds_back = 0.5
	_use("shield")
	clock.advance(0.3)

	assert_eq(results, [])
	assert_eq(finished(), ["foreman is over"])


func test_a_perk_is_told_when_the_next_one_was_refused_after_its_end() -> void:
	await client.use_item("foreman")
	server.set_items("builder", 0)
	clock.advance(59.7)
	line.seconds_back = 0.5
	_use("builder")
	clock.advance(0.4)
	assert_eq(finished(), [])

	clock.advance(0.1)
	assert_eq(results[0].reason, "INSUFFICIENT_ITEMS")
	assert_eq(finished(), ["foreman is over"])
	clock.advance(60)
	assert_eq(finished(), ["foreman is over"])


## The order never got to the server.
func test_a_perk_is_told_when_the_order_for_the_next_one_gave_up() -> void:
	await client.use_item("foreman")
	clock.advance(50)
	line.is_cut = true
	_use("builder")
	clock.advance(29)
	assert_eq(finished(), [])

	clock.advance(2)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(finished(), ["foreman is over"])


func test_another_perk_of_the_group_takes_its_place() -> void:
	await client.use_item("builder")
	var builder := client.perks()[0]
	await client.use_item("shield")
	news.clear()
	await client.use_item("foreman")

	assert_eq(_running(), ["shield", "foreman"])
	assert_eq(client.time_left(builder), 0.0)
	assert_eq(news, ["changed"])

	clock.advance(700)
	assert_eq(finished(), ["foreman is over", "shield is over"])


func test_only_the_last_perk_of_a_group_grants_something() -> void:
	await client.use_item("builder")
	await client.use_item("foreman")
	assert_eq(await _start_builds(), 4)


func test_says_what_a_perk_would_end() -> void:
	assert_null(client.perk_replaced_by("builder"))
	await client.use_item("builder")

	assert_eq(client.perk_replaced_by("foreman").item_id, "builder")
	assert_eq(client.time_left(client.perk_replaced_by("foreman")), 600.0)
	assert_eq(client.perk_replaced_by("builder").item_id, "builder", "it would start over")
	assert_null(client.perk_replaced_by("shield"))
	assert_null(client.perk_replaced_by("speed-up"))
	assert_null(client.perk_replaced_by("wand"))

	line.is_cut = true
	clock.advance(600)
	assert_null(client.perk_replaced_by("foreman"))


func test_a_perk_is_used_one_at_a_time() -> void:
	assert_eq(_missing("builder", 2), ["INVALID_COUNT"])
	var result := await client.use_item("builder", 2)

	assert_eq(result.reason, "INVALID_COUNT")
	assert_eq(news, ["changed"], "the read after a refusal")
	assert_eq(client.items_of("builder"), 3)
	assert_eq(client.perks(), [])


func test_a_perk_leaves_jobs_alone() -> void:
	await client.upgrade("woodcutter")
	var build := client.builds()[0]
	await client.use_item("foreman", 1, build)

	assert_eq(client.time_left(build), 60.0)
	assert_eq(_running(), ["foreman"])


func test_a_lost_answer_does_not_use_a_perk_twice() -> void:
	line.lost_answers = 1
	_use("builder")
	assert_eq(client.perks(), [])
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq(client.items_of("builder"), 2)
	assert_eq(client.time_left(client.perks()[0]), 599.0)
	var sent := line.sent_to("/use")
	assert_eq(sent.size(), 2)
	assert_eq(sent[0].key, sent[1].key)
	assert_eq(finished(), [])


func test_a_perk_that_was_used_without_an_answer_shows_up_later() -> void:
	line.lost_answers = 1
	_use("builder")
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(client.perks(), [])

	line.is_cut = false
	clock.advance(15)
	assert_eq(_running(), ["builder"])
	assert_eq(client.items_of("builder"), 2)
	clock.advance(600)
	assert_eq(finished(), ["builder is over"])


## The server is ahead, because the phone slept, and the perk was over when the order came again.
func test_a_perk_that_was_over_before_the_answer_came_is_told_once() -> void:
	line.lost_answers = 1
	_use("foreman")
	server.skip(60)
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq(client.items_of("foreman"), 2)
	assert_eq(client.perks(), [])
	assert_eq(finished(), ["foreman is over"])
	clock.advance(100)
	assert_eq(finished(), ["foreman is over"])


## The same, and the perk had taken the place of another one before that.
func test_a_perk_that_was_replaced_by_one_that_is_over_is_not_told() -> void:
	await client.use_item("builder")
	clock.advance(100)
	line.lost_answers = 1
	_use("foreman")
	server.skip(1000)
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq(finished(), ["foreman is over"])


func test_a_perk_that_ended_during_a_sleep_is_told_once() -> void:
	await client.use_item("foreman")
	let_phone_sleep(3600)
	clock.advance(5)

	assert_eq(finished(), ["foreman is over"])
	assert_eq(client.perks(), [])
	clock.advance(100)
	assert_eq(finished(), ["foreman is over"])
	assert_eq(await _start_builds(), 2)


## The client hasn't heard yet that the first one is over when the player uses the next one.
func test_a_perk_that_ended_before_the_next_one_began_is_told() -> void:
	await client.use_item("foreman")
	server.skip(60)
	await client.use_item("foreman")
	assert_eq(finished(), ["foreman is over"])
	assert_eq(client.time_left(client.perks()[0]), 60.0)

	server.skip(60)
	await client.use_item("builder")
	assert_eq(finished(), ["foreman is over", "foreman is over"])


func test_a_perk_that_ended_without_a_connection_is_told_at_its_time() -> void:
	await client.use_item("foreman")
	line.is_cut = true
	clock.advance(60)
	assert_eq(finished(), ["foreman is over"])
	assert_eq(client.perks(), [])

	line.is_cut = false
	clock.advance(60)
	assert_eq(finished(), ["foreman is over"])


func test_perks_are_there_after_a_restart() -> void:
	await client.use_item("foreman")
	restart()
	assert_eq(client.perks(), [])
	await client.sign_in()

	assert_eq(_running(), ["foreman"])
	clock.advance(60)
	assert_eq(finished(), ["foreman is over"])


func test_nobody_who_is_signed_out_has_perks() -> void:
	await client.use_item("foreman")
	var perk := client.perks()[0]
	client.sign_out()

	assert_eq(client.perks(), [])
	assert_eq(client.time_left(perk), 0.0)
	assert_null(client.perk_replaced_by("builder"))
	clock.advance(60)
	assert_eq(finished(), [])


func _use(item_id: String) -> void:
	@warning_ignore("missing_await")
	_keep_result(client.use_item.bind(item_id))


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _running() -> Array[String]:
	var item_ids: Array[String] = []
	for perk: FourXPerk in client.perks():
		item_ids.append(perk.item_id)
	return item_ids


func _missing(item_id: String, count: int = 1) -> Array[String]:
	return reasons(client.missing_for_item(item_id, count))


## How many jobs run and how many may run at once, when no more of them can start.
func _limits(missing: Array[FourXMissing]) -> Array[int]:
	for entry: FourXMissing in missing:
		if entry.reason.ends_with("_BUSY"):
			return [entry.needed, entry.available]
	return []


func _limits_of(building_id: String) -> Array[int]:
	return _limits(client.missing_for_upgrade(building_id))


## Starts as many builds as the client says can start, and gives how many are running then.
func _start_builds() -> int:
	for building_id: String in ["farm", "woodcutter", "sawmill", "storehouse", "hall"]:
		if client.missing_for_upgrade(building_id).is_empty():
			assert_true((await client.upgrade(building_id)).ok)
	return client.builds().size()
