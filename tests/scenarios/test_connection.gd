extends "scenario_test.gd"
## Lost answers, no connection, a busy server, and a phone that sleeps.


func test_an_order_whose_answer_got_lost_runs_once() -> void:
	await client.sign_in()
	await until_answered()
	line.lost_answers = 1
	start(client.upgrade.bind("barracks"))
	await pass_time(1)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/builds").size(), 2)
	assert_eq(client.builds().size(), 1)
	assert_eq(client.amount_of("wood"), 240)


## The order ran, its answer got lost, and the job is over when the order is sent again.
func test_a_job_that_was_over_before_its_order_was_answered() -> void:
	await client.sign_in()
	await until_answered()
	line.lost_answers = 4
	start(client.upgrade.bind("storehouse"))
	await pass_time(60)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/builds").size(), 5)
	assert_eq(finished(), ["storehouse 1"])


func test_plays_on_after_a_time_without_a_connection() -> void:
	await client.sign_in()
	await until_answered()
	await client.upgrade("storehouse")
	line.is_cut = true
	await pass_time(20)
	assert_eq(finished(), ["storehouse 1"])
	assert_false(client.is_online())

	start(client.upgrade.bind("barracks"))
	await pass_time(40)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)

	line.is_cut = false
	await pass_time(15)
	assert_true(client.is_online())
	assert_eq(client.builds(), [])
	assert_eq(client.amount_of("wood"), 270)
	assert_eq(finished(), ["storehouse 1"])


func test_waits_for_a_busy_server() -> void:
	await client.sign_in()
	await until_answered()
	set_busy(true)
	start(client.upgrade.bind("barracks"))
	await pass_time(1.9)
	assert_eq(line.sent_to("/builds").size(), 1)
	assert_eq(results, [])

	set_busy(false)
	await pass_time(0.1)
	assert_eq(line.sent_to("/builds").size(), 2)
	assert_true(results[0].ok)
	assert_true(client.is_online())


func test_a_phone_that_slept_while_jobs_ended() -> void:
	await client.sign_in()
	await client.upgrade("farm")
	await client.upgrade("sawmill")
	await pass_time(5)
	clock.sleep(100)
	skip(100)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()

	assert_eq(finished(), ["sawmill 1", "farm 2"])
	# 30 s at 1 food a second and 75 s at 2.
	assert_eq(client.amount_of("food"), 280)
	assert_eq(client.amount_of("planks"), 42)
	await pass_time(60)
	assert_eq(finished().size(), 2)
