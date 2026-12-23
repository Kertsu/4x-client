extends "scenario_test.gd"
## What a base has and makes while time passes.


func test_amounts_count_up_to_the_storage_limit() -> void:
	await client.sign_in()
	await pass_time(60.5)
	assert_eq(client.amount_of("food"), 160)
	await pass_time(839.4)
	assert_eq(client.amount_of("food"), 999)

	await pass_time(3600)
	assert_eq(client.amount_of("food"), 1000)
	await client.upgrade("storehouse")
	assert_eq(client.amount_of("food"), 1000)

	await pass_time(20)
	assert_eq(client.storage_of("food"), 1500.0)
	assert_eq(client.amount_of("food"), 1010)


func test_a_building_stops_when_its_input_runs_out() -> void:
	await client.sign_in()
	await client.upgrade("sawmill")
	await pass_time(20)
	assert_eq(client.rate_of("wood"), -3600.0)
	assert_eq(client.rate_of("planks"), 1800.0)

	await pass_time(250)
	assert_eq(client.amount_of("wood"), 10)
	assert_eq(client.amount_of("planks"), 125)

	await pass_time(3600)
	assert_eq(client.amount_of("wood"), 0)
	assert_eq(client.amount_of("planks"), 130)
	assert_eq(client.rate_of("planks"), 0.0)


## The sawmill uses more than the woodcutter brings.
func test_a_building_that_gets_too_little_input() -> void:
	await client.sign_in()
	await client.upgrade("woodcutter")
	await client.upgrade("sawmill")
	await pass_time(60)
	assert_eq(client.rate_of("wood"), -2400.0)

	await pass_time(600)
	await client.upgrade("signpost")
	await pass_time(600)
	assert_gt(client.amount_of("planks"), 190)
