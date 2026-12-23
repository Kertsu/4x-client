extends "scenario_test.gd"
## A level gives on the server what the pack said before the player paid for it.


func test_a_better_farm_makes_what_its_level_says() -> void:
	await client.sign_in()
	var now := client.what_building_gives("farm", 1).production_per_hour
	var next := client.what_building_gives("farm", 2).production_per_hour
	assert_eq(client.rate_of("food"), now["food"])
	await client.upgrade("farm")
	assert_eq(client.rate_of("food"), now["food"])

	await pass_time(30)
	assert_eq(client.rate_of("food"), next["food"])
	await client.upgrade("farm", 1)
	await pass_time(10)
	assert_eq(client.rate_of("food"), next["food"] + now["food"], "two farms add up")


func test_a_storehouse_has_the_room_that_its_level_says() -> void:
	await client.sign_in()
	var room_before := client.storage_of("food")
	for level: int in [1, 2]:
		await client.upgrade("storehouse")
		await pass_time(20)
		var given := client.what_building_gives("storehouse", level).storage
		assert_eq(client.storage_of("food"), room_before + given["food"], "in all, not on top")


## The sawmill stands still in the end, and its level still says what it could make.
func test_a_sawmill_makes_and_uses_what_its_level_says() -> void:
	await client.sign_in()
	var level := client.what_building_gives("sawmill", 1)
	await client.upgrade("sawmill")
	await pass_time(20)
	assert_eq(client.rate_of("planks"), level.production_per_hour["planks"])
	assert_eq(client.rate_of("wood"), -level.consumption_per_hour["wood"])

	await pass_time(SECONDS_PER_HOUR)
	assert_eq([client.rate_of("planks"), client.rate_of("wood")], [0.0, 0.0])


func test_one_order_has_as_many_units_as_the_level_says() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	await client.upgrade("storehouse")
	await pass_time(15)
	var most := client.what_building_gives("barracks", 1).train_capacity
	await _expect_refusal("train", ["guard", most + 1], "TRAINING_CAPACITY_EXCEEDED")
	assert_true((await client.train("guard", most)).ok)

	assert_eq(
		client.what_building_gives("storehouse", 1).train_capacity, FourXBuildingBonus.UNLIMITED
	)
	assert_true((await client.train("carrier", most + 1)).ok)


func test_what_a_level_grants_counts_when_it_is_there() -> void:
	await client.sign_in()
	var more := client.what_building_gives("hall", 2).grants["buildQueues"]
	await client.upgrade("hall")
	await pass_time(10)

	for building_id: String in ["farm", "storehouse", "barracks"].slice(0, 2 + more):
		assert_true((await client.upgrade(building_id)).ok)
	await _expect_refusal("upgrade", ["signpost"], "QUEUE_BUSY")
