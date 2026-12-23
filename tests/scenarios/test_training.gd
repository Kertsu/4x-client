extends "scenario_test.gd"


func test_trains_units() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	await pass_time(15)
	var result := await client.train("guard", 4)
	assert_true(result.ok)
	assert_eq(client.amount_of("food"), 75)
	assert_eq(client.time_left(client.trainings()[0]), 20.0)

	await pass_time(20)
	await client.train("guard", 2)
	await pass_time(10)
	assert_eq(finished(), ["barracks 1", "4 guard", "2 guard"])
	assert_eq(client.units_of("guard"), 6)


func test_refuses_training_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _expect_refusal("train", ["dragon", 1], "UNKNOWN_UNIT")
	await _expect_refusal("train", ["guard", 1], "TRAINING_BUILDING_NOT_BUILT")
	await client.upgrade("barracks")
	await pass_time(15)
	await _expect_refusal("train", ["guard", 11], "TRAINING_CAPACITY_EXCEEDED")
	await _expect_refusal("train", ["archer", 1], "PREREQUISITE_NOT_MET")

	await client.train("guard", 10)
	await _expect_refusal("train", ["guard", 1], "TRAINING_BUSY")
	await pass_time(50)
	await _expect_refusal("train", ["guard", 10], "INSUFFICIENT_RESOURCES")


func test_refuses_a_number_of_units_it_never_takes() -> void:
	await client.sign_in()
	for count: int in [0, -1, 10_001]:
		var result := await client.train("guard", count)
		assert_eq(result.reason, "BAD_REQUEST")
		await until_answered()
