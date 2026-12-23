extends "support/client_test.gd"
## Questions about the base: time, amounts, and what is read again when.

const PackInMemory := preload("support/pack_in_memory.gd")


func test_time_left_is_right_when_the_phone_clock_is_wrong() -> void:
	clock.change_wall_clock(-86_400 * 365)
	await client.sign_in()
	await client.upgrade("barracks")

	assert_eq(client.time_left(client.builds()[0]), 15.0)
	clock.advance(4.5)
	assert_eq(client.time_left(client.builds()[0]), 10.5)


func test_time_left_is_right_when_the_phone_clock_is_changed() -> void:
	await client.sign_in()
	await client.upgrade("barracks")

	for seconds: float in [86_400, -7 * 86_400, 3600]:
		clock.change_wall_clock(seconds)
		assert_eq(client.time_left(client.builds()[0]), 15.0)
		assert_eq(client.amount_of("food"), 100)
	assert_eq(finished(), [])

	# It can't tell this from a sleep, so it asks the server, and that says the same.
	clock.advance(5)
	assert_eq(client.time_left(client.builds()[0]), 10.0)
	assert_eq(finished(), [])


func test_time_left_is_zero_once_the_job_has_ended() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	var build := client.builds()[0]
	clock.advance(100)

	assert_eq(client.time_left(build), 0.0)


func test_amounts_count_up_without_asking_the_server() -> void:
	await client.sign_in()
	line.sent.clear()
	clock.advance(60.9)

	assert_eq(client.amount_of("food"), 160)
	assert_eq(client.rate_of("food"), 3600.0)
	assert_eq(line.reads(), 0)


func test_amounts_stop_at_the_limit_and_the_base_is_read_then() -> void:
	server.set_amount("food", 500)
	await client.sign_in()
	line.sent.clear()
	clock.advance(499.9)
	assert_eq(client.amount_of("food"), 999)
	assert_eq(line.reads(), 0)

	clock.advance(0.1)
	assert_eq(client.amount_of("food"), 1000)
	assert_eq(line.reads(), 1)

	clock.advance(3600)
	assert_eq(client.amount_of("food"), 1000)
	assert_eq(client.storage_of("food"), 1000.0)
	assert_eq(line.reads(), 1)


func test_reads_the_base_when_a_resource_runs_out_because_other_rates_change() -> void:
	server.set_level("sawmill", 1)
	server.set_amount("wood", 100)
	await client.sign_in()
	assert_eq(client.rate_of("wood"), -3600.0)
	assert_eq(client.rate_of("planks"), 1800.0)

	clock.advance(100)
	assert_eq(client.amount_of("wood"), 0)
	clock.advance(100)
	assert_eq(client.amount_of("wood"), 0)
	assert_eq(client.rate_of("planks"), 0.0)
	assert_eq(client.amount_of("planks"), 50)


func test_reads_the_base_when_a_full_store_stops_a_building() -> void:
	server.set_level("sawmill", 1)
	server.set_amount("wood", 1000)
	server.set_amount("planks", 450)
	await client.sign_in()
	clock.advance(100)

	assert_eq(client.amount_of("planks"), 500)
	assert_eq(client.rate_of("wood"), 0.0)
	assert_eq(client.amount_of("wood"), 900)


## The sawmill takes far more wood than comes in, so the store is as good as empty all the time.
## Every phone with such a base would read it every second otherwise.
func test_reads_for_limits_get_further_apart_when_one_leads_to_the_next() -> void:
	line.switch_to(FourXFakeServer.new(_trickling_pack(), clock))
	await client.sign_in()
	clock.advance(600)

	assert_eq(client.amount_of("wood"), 0)
	assert_between(line.reads(), 5, 20)


## An order can change every rate, so what was learned about the limits before it is worth nothing.
func test_reads_for_a_limit_at_once_after_an_order() -> void:
	line.switch_to(FourXFakeServer.new(_trickling_pack(), clock))
	await client.sign_in()
	clock.advance(600)
	line.sent.clear()
	while line.reads() == 0:
		clock.advance(1)
	clock.advance(5)
	assert_eq(line.reads(), 1, "the next one is far away")

	assert_true((await client.upgrade("signpost")).ok)
	clock.advance(5)
	assert_gt(line.reads(), 1)


func test_the_finished_level_counts_before_the_server_was_asked() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	line.is_cut = true
	clock.advance(15)

	assert_eq(client.level_of("barracks"), 1)
	assert_eq(client.builds().size(), 0)


func test_finished_research_counts_before_the_server_was_asked() -> void:
	await client.sign_in()
	assert_eq(client.research_ids(), ["archery", "logistics", "fletching", "counting"])
	assert_eq(client.research_level_of("archery"), 0)

	await client.research("archery")
	line.is_cut = true
	clock.advance(60)
	assert_eq(client.research_level_of("archery"), 1)
	assert_eq(client.researches(), [])
	assert_eq(client.cost_of_research("archery").seconds, 90)
	assert_eq(
		reasons(client.missing_for_research("archery")),
		["PREREQUISITE_NOT_MET", "INSUFFICIENT_ITEMS"]
	)
	assert_eq(client.missing_for_research("fletching").size(), 1)


func test_a_level_that_adds_queues_brings_them_with_the_next_read() -> void:
	server.set_research("archery", 1)
	server.set_research("logistics", 1)
	server.add_build("hall", 600)
	server.add_build("farm", 600)
	await client.sign_in()
	await client.research("logistics")
	line.is_cut = true
	clock.advance(30)
	assert_eq(client.research_level_of("logistics"), 2)
	assert_eq(reasons(client.missing_for_upgrade("signpost")), ["QUEUE_BUSY"])

	line.is_cut = false
	clock.advance(15)
	assert_eq(reasons(client.missing_for_upgrade("signpost")), [])


func test_a_game_without_research_has_none() -> void:
	var kinds := {
		"resources": [{"id": "food", "defaultStorage": 100}],
		"buildings": [{"id": "hall", "levels": [{"buildSeconds": 1}]}],
	}
	var pack := PackInMemory.new(kinds)
	client = FourXClient.new(FourXFakeServer.new(pack, clock), pack, null, clock)
	add_child_autofree(client)
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_eq(client.research_ids(), [])
	assert_eq(client.researches(), [])
	assert_eq(client.research_level_of("archery"), 0)
	assert_eq(reasons(client.missing_for_research("archery")), ["UNKNOWN_RESEARCH"])
	assert_eq((await client.research("archery")).reason, "UNKNOWN_RESEARCH")
	assert_eq(reasons(client.missing_for_upgrade("hall")), [])


func test_a_resource_without_a_limit_has_endless_room() -> void:
	await client.sign_in()
	assert_eq(client.storage_of("gems"), INF)
	assert_eq(client.amount_of("gems"), 5)


func test_gives_prices_and_everything_that_is_missing() -> void:
	await client.sign_in()

	assert_eq(client.cost_of_upgrade("barracks").resources, {"wood": 60})
	assert_eq(client.cost_of_upgrade("barracks").seconds, 15)
	assert_eq(reasons(client.missing_for_upgrade("barracks")), [])
	assert_eq(client.cost_of_research("archery").resources, {"food": 40})
	assert_eq(client.cost_of_research("archery").seconds, 60)
	assert_eq(reasons(client.missing_for_research("archery")), [])
	assert_eq(client.cost_of_training("archer", 2).resources, {"food": 60, "wood": 25})
	assert_eq(
		reasons(client.missing_for_training("archer", 12)),
		[
			"TRAINING_BUILDING_NOT_BUILT",
			"PREREQUISITE_NOT_MET",
			"PREREQUISITE_NOT_MET",
			"INSUFFICIENT_RESOURCES",
			"INSUFFICIENT_ITEMS",
		]
	)


## The sawmill takes far more wood than comes in.
func _trickling_pack() -> PackInMemory:
	var resources := [
		{"id": "wood", "starting": 1, "defaultStorage": 1000},
		{"id": "planks", "defaultStorage": 1000},
	]
	var trickle := {"buildSeconds": 0, "productionPerHour": {"wood": 10}}
	var sawmill := {
		"buildSeconds": 0,
		"consumptionPerHour": {"wood": 3600},
		"productionPerHour": {"planks": 1800},
	}
	var buildings := [
		{"id": "woodcutter", "startingLevel": 1, "levels": [trickle]},
		{"id": "sawmill", "startingLevel": 1, "levels": [sawmill]},
		{"id": "signpost", "levels": [{"buildSeconds": 60}]},
	]
	return PackInMemory.new({"resources": resources, "buildings": buildings})
