extends "support/client_test.gd"
## What the client tells a game, and when.


func before_each() -> void:
	super()
	server.set_level("barracks", 1)
	await client.sign_in()
	news.clear()


func test_tells_a_finished_build_once_when_it_ends() -> void:
	await client.upgrade("storehouse")
	clock.advance(9.9)
	assert_eq(finished(), [])
	assert_eq(client.storage_of("food"), 1000.0)

	clock.advance(0.1)
	assert_eq(finished(), ["storehouse 1"])
	assert_eq(client.level_of("storehouse"), 1)
	assert_eq(client.storage_of("food"), 1500.0)

	clock.advance(3600)
	assert_eq(finished(), ["storehouse 1"])


func test_tells_finished_training_once_when_it_ends() -> void:
	await client.train("guard", 3)
	clock.advance(15)
	assert_eq(finished(), ["3 guard"])
	assert_eq(client.units_of("guard"), 3)

	clock.advance(3600)
	assert_eq(finished(), ["3 guard"])
	assert_eq(client.units_of("guard"), 3)


## The answer to the order is in, and reads that waited for the connection go on right after it.
func test_tells_a_job_only_when_it_ends_that_was_ordered_before_waiting_reads() -> void:
	client.quests.is_known()
	clock.advance(1)
	line.is_cut = true
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.quests.is_known()
	clock.advance(1.2)
	line.is_cut = false
	await client.train("guard", 3)
	assert_eq(finished(), [])
	assert_eq(client.time_left(client.trainings()[0]), 15.0)

	clock.advance(15)
	assert_eq(finished(), ["3 guard"])


func test_tells_finished_research_once_when_it_ends() -> void:
	await client.research("archery")
	clock.advance(59.9)
	assert_eq(finished(), [])

	clock.advance(0.1)
	assert_eq(finished(), ["archery 1"])
	assert_eq(client.research_level_of("archery"), 1)
	clock.advance(3600)
	assert_eq(finished(), ["archery 1"])


func test_tells_research_once_that_ended_without_a_connection() -> void:
	await client.research("archery")
	line.is_cut = true
	clock.advance(60)
	assert_eq(finished(), ["archery 1"])

	line.is_cut = false
	clock.advance(60)
	assert_eq(finished(), ["archery 1"])


func test_tells_research_once_that_ended_while_the_phone_was_asleep() -> void:
	await client.research("archery")
	let_phone_sleep(3600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(finished(), ["archery 1"])

	clock.advance(60)
	assert_eq(finished(), ["archery 1"])


func test_the_base_has_changed_by_the_time_a_job_is_told() -> void:
	var levels: Array[int] = []
	client.build_finished.connect(
		func(_build: FourXBuild) -> void: levels.append(client.level_of("storehouse"))
	)
	await client.upgrade("storehouse")
	news.clear()
	line.is_cut = true
	clock.advance(10)

	assert_eq(levels, [1])
	assert_eq(news.slice(0, 2), ["changed", "storehouse 1"])


func test_tells_jobs_in_the_order_they_end() -> void:
	await client.upgrade("sawmill")
	await client.upgrade("storehouse")
	await client.train("guard", 3)
	await client.research("archery")
	clock.advance(60)

	assert_eq(finished(), ["storehouse 1", "3 guard", "sawmill 1", "archery 1"])


func test_tells_jobs_in_the_order_they_ended_while_the_phone_was_asleep() -> void:
	await client.upgrade("sawmill")
	await client.upgrade("storehouse")
	await client.train("guard", 3)
	await client.research("archery")
	let_phone_sleep(60)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)

	assert_eq(finished(), ["storehouse 1", "3 guard", "sawmill 1", "archery 1"])


func test_tells_a_job_that_ends_without_a_connection_once() -> void:
	await client.upgrade("storehouse")
	line.is_cut = true
	clock.advance(60)
	assert_eq(finished(), ["storehouse 1"])

	line.is_cut = false
	clock.advance(60)
	assert_eq(finished(), ["storehouse 1"])
	assert_eq(client.storage_of("food"), 1500.0)


func test_tells_a_job_once_that_ended_while_the_phone_was_asleep() -> void:
	await client.upgrade("storehouse")
	let_phone_sleep(3600)
	assert_eq(finished(), [])

	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(finished(), ["storehouse 1"])
	clock.advance(60)
	assert_eq(finished(), ["storehouse 1"])


## A computer says nothing when it wakes up, so the client has to find out.
func test_notices_a_sleep_by_itself() -> void:
	await client.upgrade("storehouse")
	let_phone_sleep(3600)
	clock.advance(5)

	assert_eq(finished(), ["storehouse 1"])


func test_tells_a_job_once_that_ends_while_the_base_is_being_read() -> void:
	await client.upgrade("storehouse")
	clock.advance(9)
	server.answer_delay_seconds = 2
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1.5)
	assert_eq(finished(), ["storehouse 1"])

	clock.advance(60)
	assert_eq(finished(), ["storehouse 1"])
	assert_eq(client.storage_of("food"), 1500.0)


## The order ran, its answer got lost, and the job is over when the order is sent again.
func test_tells_a_job_that_was_over_before_its_order_was_answered() -> void:
	line.lost_answers = 4
	var order := client.upgrade.bind("storehouse")
	@warning_ignore("missing_await")
	order.call()
	clock.advance(60)

	assert_eq(line.sent_to("/builds").size(), 5)
	assert_eq(finished(), ["storehouse 1"])


func test_tells_research_that_was_over_before_its_order_was_answered() -> void:
	line.lost_answers = 4
	var order := client.research.bind("logistics")
	@warning_ignore("missing_await")
	order.call()
	clock.advance(60)

	assert_eq(line.sent_to("/research").size(), 5)
	assert_eq(finished(), ["logistics 1"])


func test_tells_a_job_that_takes_no_time() -> void:
	await client.upgrade("signpost")
	assert_eq(finished(), ["signpost 1"])

	clock.advance(60)
	assert_eq(finished(), ["signpost 1"])
	assert_eq(client.level_of("signpost"), 1)
	assert_eq(client.builds().size(), 0)


func test_a_finished_build_brings_the_new_rates() -> void:
	await client.upgrade("farm")
	assert_eq(client.rate_of("food"), 3600.0)
	clock.advance(30)
	assert_eq(client.rate_of("food"), 7200.0)


func test_tells_that_the_connection_is_gone_and_back() -> void:
	line.is_cut = true
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(news, ["lost"])
	assert_false(client.is_online())

	clock.advance(60)
	assert_eq(news, ["lost"])

	line.is_cut = false
	clock.advance(15)
	assert_eq(news, ["lost", "changed", "restored"])
	assert_true(client.is_online())


func test_reads_the_base_when_the_server_rings() -> void:
	line.has_doorbell = true
	server.set_amount("food", 7)

	assert_eq(news, ["changed"])
	assert_eq(client.amount_of("food"), 7)


## The read that is under way left before the second change, so its answer doesn't have it.
func test_reads_once_more_when_the_server_rings_during_a_read() -> void:
	line.has_doorbell = true
	line.sent.clear()
	line.seconds_back = 1
	server.set_amount("planks", 7)
	clock.advance(0.5)
	server.set_amount("planks", 3)

	clock.advance(0.5)
	assert_eq(client.amount_of("planks"), 7)
	clock.advance(1)
	assert_eq(client.amount_of("planks"), 3)
	assert_eq(line.reads(), 2)


## The answer that is being told left before the change.
func test_reads_once_more_when_the_server_rings_while_it_tells_something() -> void:
	line.has_doorbell = true
	client.base_changed.connect(server.set_amount.bind("planks", 9), CONNECT_ONE_SHOT)
	server.set_amount("planks", 7)

	assert_eq(client.amount_of("planks"), 9)


func test_tells_nothing_more_once_it_is_signed_out() -> void:
	await client.upgrade("storehouse")
	news.clear()
	client.sign_out()
	clock.advance(60)

	assert_eq(news, [])


## A game may do anything when it hears something, also leave.
func test_can_be_signed_out_while_it_tells_something() -> void:
	await client.upgrade("storehouse")
	await client.train("guard", 2)
	client.base_changed.connect(client.sign_out)
	news.clear()
	clock.advance(60)

	assert_eq(news, ["changed"])
	assert_false(client.is_signed_in())
