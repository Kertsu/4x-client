extends "../support/client_test.gd"
## The states a fake server can be put in, as the client sees them.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")


func before_each() -> void:
	super()
	line.has_doorbell = true


func test_starts_a_base_with_what_the_pack_gives() -> void:
	await client.sign_in()

	assert_eq(client.amount_of("food"), 100)
	assert_eq(client.amount_of("planks"), 0)
	assert_eq(client.level_of("farm"), 1)
	assert_eq(client.level_of("barracks"), 0)
	assert_eq(client.units_of("guard"), 0)


func test_can_be_prepared_before_signing_in() -> void:
	server.set_amount("food", 640)
	server.set_level("barracks", 2)
	server.set_units("guard", 12)
	server.add_build("hall", 5)
	await client.sign_in()

	assert_eq(client.amount_of("food"), 640)
	assert_eq(client.level_of("barracks"), 2)
	assert_eq(client.units_of("guard"), 12)
	assert_eq(client.time_left(client.builds()[0]), 5.0)


func test_fills_every_store() -> void:
	server.set_level("storehouse", 1)
	await client.sign_in()
	server.fill_storage()

	assert_eq(client.amount_of("food"), 1500)
	assert_eq(client.amount_of("planks"), 500)
	assert_eq(client.amount_of("gems"), 5)


func test_fills_a_store_that_was_just_built() -> void:
	await client.sign_in()
	server.add_build("storehouse", 5)
	clock.advance(5)
	server.fill_storage()

	assert_eq(client.amount_of("food"), 1500)


func test_has_jobs_that_are_about_to_end() -> void:
	await client.sign_in()
	server.add_build("hall", 2)
	server.add_training("guard", 6, 3)
	clock.advance(3)

	assert_eq(finished(), ["hall 2", "6 guard"])
	assert_eq(client.level_of("hall"), 2)
	assert_eq(client.units_of("guard"), 6)


func test_loses_its_connection_and_finds_it_again() -> void:
	await client.sign_in()
	news.clear()
	server.is_reachable = false
	assert_eq(news, ["lost"])

	server.is_reachable = true
	assert_eq(news, ["lost", "changed", "restored"])


func test_gets_busy() -> void:
	await client.sign_in()
	server.is_busy = true
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_upgrade("barracks", results)
	clock.advance(10)
	assert_eq(results.size(), 0)
	assert_true(client.is_online())

	server.is_busy = false
	clock.advance(2)
	assert_true(results[0].ok)


func test_takes_its_time_to_answer() -> void:
	await client.sign_in()
	server.answer_delay_seconds = 0.5
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_upgrade("barracks", results)

	clock.advance(0.4)
	assert_eq(results.size(), 0)
	clock.advance(0.1)
	assert_eq(results.size(), 1)


func test_loses_an_answer_after_doing_the_work() -> void:
	await client.sign_in()
	server.lose_next_answer()
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_upgrade("barracks", results)
	assert_eq(results.size(), 0)

	clock.advance(1)
	assert_true(results[0].ok)
	assert_eq(client.builds().size(), 1)


func test_tells_a_job_once_when_the_answer_before_it_got_lost() -> void:
	await client.sign_in()
	server.lose_next_answer()
	server.set_amount("wood", 1000)
	await client.upgrade("storehouse")
	assert_eq(finished(), [])

	clock.advance(10)
	assert_eq(finished(), ["storehouse 1"])


func test_moves_on_in_time() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	server.skip(600)

	assert_eq(finished(), ["barracks 1"])
	assert_eq(client.amount_of("food"), 700)


func test_gives_a_new_player_a_new_base() -> void:
	await client.sign_in()
	server.set_amount("food", 900)
	client.sign_out()
	await client.sign_in()

	assert_eq(client.amount_of("food"), 100)


func test_ends_the_session() -> void:
	await client.sign_in()
	server.end_session()
	assert_eq(ended, ["signed-in-elsewhere"])

	await client.sign_in()
	server.end_session("sign-out-everywhere")
	assert_eq(ended[1], "sign-out-everywhere")


func test_takes_items_as_payment() -> void:
	server.set_level("barracks", 2)
	server.set_items("permit", 3)
	await client.sign_in()

	assert_eq(reasons(client.missing_for_training("archer", 3)), ["PREREQUISITE_NOT_MET"])
	assert_eq(
		reasons(client.missing_for_training("archer", 4)),
		["PREREQUISITE_NOT_MET", "INSUFFICIENT_RESOURCES", "INSUFFICIENT_ITEMS"]
	)


## The client always names the right queue, so this asks the server itself.
func test_finds_a_job_only_in_its_own_queue() -> void:
	server.set_items("speed-up", 1)
	await client.sign_in()
	await client.upgrade("farm")
	var order := line.sent[-1]
	var target := {"queue": "training", "jobId": client.builds()[0].id}
	var use := RequestScript.action(
		order.path.get_base_dir() + "/items/speed-up/use", {"count": 1, "target": target}
	)
	use.token = order.token

	assert_eq((await server.send(use)).code(), "INVALID_TARGET")
	target.queue = "build"
	assert_true((await server.send(use)).is_ok())


func test_has_research_that_an_order_needs() -> void:
	server.set_level("barracks", 2)
	server.set_items("permit", 3)
	server.set_research("archery", 1)
	await client.sign_in()

	assert_eq(reasons(client.missing_for_training("archer", 3)), [])


func _upgrade(building_id: String, results: Array[FourXResult]) -> void:
	results.append(await client.upgrade(building_id))
