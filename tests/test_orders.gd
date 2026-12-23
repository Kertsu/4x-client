extends "support/client_test.gd"
## Orders: resending, waiting, refusals, and which answer counts.

const ForgetfulServer := preload("res://tests/support/forgetful_server.gd")

var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_an_upgrade_starts_at_once() -> void:
	var result := await client.upgrade("barracks")

	assert_true(result.ok)
	assert_eq(result.reason, "")
	assert_eq(client.builds().size(), 1)
	assert_eq(client.builds()[0].building_id, "barracks")
	assert_eq(client.builds()[0].level, 1)
	assert_eq(client.amount_of("wood"), 240)
	assert_eq(news, ["changed"])


func test_training_starts_at_once() -> void:
	server.set_level("barracks", 1)
	var result := await client.train("guard", 4)

	assert_true(result.ok)
	assert_eq(client.trainings()[0].unit_id, "guard")
	assert_eq(client.trainings()[0].count, 4)
	assert_eq(client.time_left(client.trainings()[0]), 20.0)
	assert_eq(client.amount_of("food"), 60)


func test_research_starts_at_once() -> void:
	var result := await client.research("archery")

	assert_true(result.ok)
	assert_eq(client.researches()[0].research_id, "archery")
	assert_eq(client.researches()[0].level, 1)
	assert_ne(client.researches()[0].id, "")
	assert_eq(client.time_left(client.researches()[0]), 60.0)
	assert_eq(client.amount_of("food"), 60)
	assert_eq(client.research_level_of("archery"), 0)


func test_nobody_who_is_signed_out_can_order_research() -> void:
	client.sign_out()

	assert_eq((await client.research("archery")).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(reasons(client.missing_for_research("archery")), [FourXResult.NOT_SIGNED_IN])
	assert_eq(client.researches(), [])


func test_a_refusal_is_a_result_with_the_code_of_the_engine() -> void:
	var result := await client.train("guard", 4)

	assert_false(result.ok)
	assert_eq(result.reason, "TRAINING_BUILDING_NOT_BUILT")
	assert_eq(client.missing_for_training("guard", 4)[0].reason, result.reason)


func test_a_code_this_version_does_not_know_is_a_result_too() -> void:
	server.refuse_next_order("MOON_IN_THE_WRONG_PHASE")
	var result := await client.upgrade("barracks")

	assert_false(result.ok)
	assert_eq(result.reason, "MOON_IN_THE_WRONG_PHASE")
	assert_ne(result.message, "")


func test_reads_the_base_after_a_refusal() -> void:
	server.set_amount("wood", 0)
	assert_eq(reasons(client.missing_for_upgrade("barracks")), [])

	var result := await client.upgrade("barracks")
	assert_eq(result.reason, "INSUFFICIENT_RESOURCES")
	assert_eq(reasons(client.missing_for_upgrade("barracks")), ["INSUFFICIENT_RESOURCES"])


func test_an_order_whose_answer_got_lost_runs_once() -> void:
	line.lost_answers = 1
	_upgrade("barracks")
	assert_eq(results.size(), 0)
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq(_keys().size(), 2)
	assert_eq(_keys()[0], _keys()[1])
	assert_eq(client.builds().size(), 1)
	assert_eq(client.amount_of("wood"), 240)


func test_a_new_tap_is_a_new_order() -> void:
	server.set_level("barracks", 1)
	server.set_level("storehouse", 1)
	_train("guard", 1)
	_train("guard", 1)

	assert_eq(_keys().size(), 2)
	assert_ne(_keys()[0], _keys()[1])
	assert_true(results[0].ok)
	assert_eq(results[1].reason, "TRAINING_BUSY")


func test_waits_for_a_busy_server_and_tries_again() -> void:
	server.is_busy = true
	_upgrade("barracks")
	clock.advance(1.5)
	server.is_busy = false
	assert_eq(results.size(), 0)
	assert_eq(_keys().size(), 1)

	clock.advance(0.5)
	assert_true(results[0].ok)
	assert_eq(_keys()[0], _keys()[1])
	assert_eq(client.builds().size(), 1)


func test_says_so_when_the_server_stays_busy() -> void:
	server.is_busy = true
	_upgrade("barracks")
	clock.advance(30)

	assert_eq(results[0].reason, "SERVER_BUSY")


func test_an_order_that_ran_without_an_answer_shows_up_later() -> void:
	line.lost_answers = 1
	_upgrade("woodcutter")
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(client.builds().size(), 0)

	line.is_cut = false
	clock.advance(15)
	assert_true(client.is_online())
	assert_eq(client.builds().size(), 1)
	assert_eq(client.amount_of("wood"), 290)


func test_an_order_that_ran_before_the_server_got_busy_shows_up_later() -> void:
	line.lost_answers = 1
	_upgrade("woodcutter")
	server.is_busy = true
	clock.advance(31)
	assert_eq(results[0].reason, "SERVER_BUSY")
	assert_eq(client.builds().size(), 0)

	server.is_busy = false
	clock.advance(15)
	assert_eq(client.builds().size(), 1)
	assert_eq(client.amount_of("wood"), 290)


## The read left first, so its answer knows nothing of the order.
func test_a_late_answer_does_not_replace_newer_state() -> void:
	server.answer_delay_seconds = 3
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(line.reads(), 1)
	clock.advance(1)
	_upgrade("barracks")
	clock.advance(60)

	assert_true(results[0].ok)
	assert_eq(client.level_of("barracks"), 1)
	assert_eq(finished(), ["barracks 1"])


func test_shows_the_new_base_before_it_gives_the_result() -> void:
	var seen: Array[int] = []
	client.base_changed.connect(func() -> void: seen.append(client.builds().size()))
	await client.upgrade("barracks")

	assert_eq(seen, [1])


## A result comes while the client is still at work, and a game may leave right then.
func test_the_client_can_be_freed_with_the_result_in_hand() -> void:
	server.answer_delay_seconds = 1
	@warning_ignore("missing_await")
	_upgrade_and_leave("barracks")
	clock.advance(60)

	assert_true(results[0].ok)
	assert_false(is_instance_valid(client))


func test_a_base_the_server_has_forgotten_refuses_orders() -> void:
	line.switch_to(ForgetfulServer.new(server))
	var result := await client.upgrade("barracks")

	assert_eq(result.reason, "NOT_FOUND")
	clock.advance(60)
	assert_eq(line.reads(), 1)


func _upgrade(building_id: String) -> void:
	@warning_ignore("missing_await")
	_keep_result(client.upgrade.bind(building_id))


func _upgrade_and_leave(building_id: String) -> void:
	results.append(await client.upgrade(building_id))
	client.free()


func _train(unit_id: String, count: int) -> void:
	@warning_ignore("missing_await")
	_keep_result(client.train.bind(unit_id, count))


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _keys() -> Array[String]:
	var keys: Array[String] = []
	for request: FourXConnection.Request in line.sent:
		if request.key:
			keys.append(request.key)
	return keys
