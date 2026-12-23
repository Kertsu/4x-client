extends "scenario_test.gd"


func test_chooses_a_role_once() -> void:
	await client.sign_in()
	assert_eq(client.role(), "")
	await _expect_refusal("choose_role", ["wizard"], "UNKNOWN_ROLE")
	var result := await client.choose_role("raider")
	assert_true(result.ok)
	assert_eq(client.role(), "raider")

	await _expect_refusal("choose_role", ["raider"], "ROLE_ALREADY_CHOSEN")
	await _expect_refusal("choose_role", ["mason"], "ROLE_ALREADY_CHOSEN")
	await _expect_refusal("choose_role", ["wizard"], "UNKNOWN_ROLE")
	assert_eq(client.role(), "raider")


func test_a_role_lets_more_run_at_once() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	await client.upgrade("farm")
	await _expect_refusal("upgrade", ["storehouse"], "QUEUE_BUSY")
	await client.choose_role("mason")
	assert_true((await client.upgrade("storehouse")).ok)
	await _expect_refusal("upgrade", ["woodcutter"], "QUEUE_BUSY")

	await pass_time(15)
	assert_true((await client.train("guard", 2)).ok)
	assert_true((await client.train("guard", 1)).ok)
	await _expect_refusal("train", ["guard", 1], "TRAINING_BUSY")


func test_a_role_whose_answer_got_lost_is_chosen_once() -> void:
	await client.sign_in()
	await until_answered()
	line.lost_answers = 1
	start(client.choose_role.bind("mason"))
	await pass_time(1)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/role").size(), 2)
	assert_eq(client.role(), "mason")
