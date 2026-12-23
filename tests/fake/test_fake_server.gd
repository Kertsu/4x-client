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


## A game can be prepared long before the player founds the base.
func test_what_was_prepared_waits_for_the_founding() -> void:
	server.set_amount("food", 640)
	server.add_build("hall", 5)
	server.add_training("guard", 3, 90)
	server.set_role("mason")
	server.add_perk("shield", 30)
	server.add_perk("builder", 90)
	clock.advance(60)
	server.set_items("permit", 1)
	await client.sign_in()

	assert_eq(client.amount_of("food"), 640)
	assert_eq(client.level_of("hall"), 2)
	assert_eq(client.time_left(client.trainings()[0]), 30.0)
	assert_eq(client.role(), "mason")
	assert_eq(client.perks().size(), 1, "the shield is over")
	var builder := client.perks()[0]
	assert_eq(client.time_left(builder), 30.0)
	assert_eq(builder.ends_ms - builder.started_ms, 90_000)


## The base was there on none of the days before, so none of them pays for a quest.
func test_no_day_before_the_founding_pays_for_quests() -> void:
	server.set_level("storehouse", 1)
	server.set_quest_points("chest", 0, 10)
	server.add_build("hall", 5)
	server.fill_storage()
	clock.advance(3 * 24 * 3600)
	await client.sign_in()
	client.quests.is_known()
	clock.advance(0)

	assert_eq(client.level_of("hall"), 2)
	assert_eq(client.amount_of("gems"), 5)
	assert_eq(client.amount_of("food"), 1500)
	assert_eq(client.quests.waiting(), 1, "the storehouse is there")


func test_has_any_role() -> void:
	server.set_role("mason")
	await client.sign_in()
	assert_eq(client.role(), "mason")
	assert_eq(reasons(client.missing_for_role("raider")), ["ROLE_ALREADY_CHOSEN"])

	server.set_role("")
	assert_eq(client.role(), "")
	assert_eq(reasons(client.missing_for_role("raider")), [])


func test_has_perks_that_are_about_to_end() -> void:
	server.add_perk("builder", 5)
	await client.sign_in()
	assert_eq(client.time_left(client.perks()[0]), 5.0)

	server.add_perk("shield", 3)
	server.add_perk("foreman", 4)
	assert_eq(client.perks().size(), 2)
	assert_eq(client.items_of("foreman"), 0)
	clock.advance(4)
	assert_eq(finished(), ["shield is over", "foreman is over"])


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
	server.add_research("archery", 4)
	clock.advance(4)

	assert_eq(finished(), ["hall 2", "6 guard", "archery 1"])
	assert_eq(client.level_of("hall"), 2)
	assert_eq(client.units_of("guard"), 6)
	assert_eq(client.research_level_of("archery"), 1)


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


func test_has_a_streak_with_the_next_reward_waiting() -> void:
	server.set_streak(4)
	await client.sign_in()
	client.daily_reward.is_known()
	clock.advance(0)

	assert_eq(client.daily_reward.streak(), 4)
	assert_true(client.daily_reward.is_waiting())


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


func test_takes_the_items_that_a_build_costs() -> void:
	server.set_items("permit", 3)
	await client.sign_in()
	assert_true((await client.upgrade("monument")).ok)

	assert_eq(client.items_of("permit"), 2)


func test_takes_the_items_that_research_costs() -> void:
	server.set_level("barracks", 1)
	server.set_items("permit", 1)
	server.set_research("archery", 1)
	await client.sign_in()
	assert_true((await client.research("archery")).ok)
	clock.advance(90)
	assert_eq(client.research_level_of("archery"), 2)

	server.set_research("archery", 1)
	assert_eq(reasons(client.missing_for_research("archery")), ["INSUFFICIENT_ITEMS"])


func test_ends_the_next_level_of_a_research() -> void:
	server.set_research("archery", 1)
	server.add_research("archery", 5)
	await client.sign_in()
	assert_eq(client.researches()[0].level, 2)
	clock.advance(5)

	assert_eq(finished(), ["archery 2"])


func test_has_research_that_an_order_needs() -> void:
	server.set_level("barracks", 2)
	server.set_items("permit", 3)
	server.set_research("archery", 1)
	await client.sign_in()

	assert_eq(reasons(client.missing_for_training("archer", 3)), [])


## Only the level it has now gives queues, not the ones before it.
func test_has_the_queues_that_finished_research_gives() -> void:
	server.set_research("logistics", 1)
	server.add_research("archery", 600)
	await client.sign_in()
	assert_eq(reasons(client.missing_for_research("counting")), [])

	server.set_research("logistics", 2)
	server.add_build("hall", 600)
	server.add_build("farm", 600)
	assert_eq(reasons(client.missing_for_research("counting")), ["RESEARCH_BUSY"])
	assert_eq(reasons(client.missing_for_upgrade("signpost")), [])


func _upgrade(building_id: String, results: Array[FourXResult]) -> void:
	results.append(await client.upgrade(building_id))
