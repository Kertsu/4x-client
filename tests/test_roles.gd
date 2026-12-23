extends "support/client_test.gd"
## Roles: what the pack has, choosing one, and what it gives.

const PackInMemory := preload("support/pack_in_memory.gd")

var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_shows_every_role_of_the_pack() -> void:
	assert_eq(client.role_ids(), ["mason", "raider"])
	assert_eq(
		client.find_role("mason").grants, {"marches": 1, "buildQueues": 1, "trainingQueues": 1}
	)
	assert_eq(client.find_role("raider").id, "raider")
	assert_eq(client.find_role("raider").grants, {})
	assert_null(client.find_role("wizard"))


func test_a_player_chooses_a_role_once() -> void:
	assert_eq(client.role(), "")
	assert_eq(_missing("raider"), [])
	var result := await client.choose_role("raider")

	assert_true(result.ok)
	assert_eq(client.role(), "raider")
	assert_eq(news, ["changed"])
	assert_eq(_missing("mason"), ["ROLE_ALREADY_CHOSEN"])
	assert_eq((await client.choose_role("mason")).reason, "ROLE_ALREADY_CHOSEN")
	assert_eq(client.role(), "raider")


func test_does_not_choose_a_role_the_pack_does_not_have() -> void:
	assert_eq(_missing("wizard"), ["UNKNOWN_ROLE"])
	assert_eq((await client.choose_role("wizard")).reason, "UNKNOWN_ROLE")
	assert_eq(client.role(), "")


## The base starts with two queues for builds.
func test_what_a_role_grants_counts_at_once() -> void:
	await client.upgrade("farm")
	await client.upgrade("storehouse")
	assert_eq(reasons(client.missing_for_upgrade("barracks")), ["QUEUE_BUSY"])

	await client.choose_role("mason")
	assert_eq(reasons(client.missing_for_upgrade("barracks")), [])
	assert_true((await client.upgrade("barracks")).ok)
	assert_eq(client.builds().size(), 3)


func test_a_role_lets_more_units_train_at_once() -> void:
	server.set_level("barracks", 1)
	await client.train("guard", 1)
	assert_eq(reasons(client.missing_for_training("guard", 1)), ["TRAINING_BUSY"])

	await client.choose_role("mason")
	assert_eq(reasons(client.missing_for_training("guard", 1)), [])


func test_a_lost_answer_does_not_choose_twice() -> void:
	line.lost_answers = 1
	_choose("mason")
	assert_eq(client.role(), "")
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq(client.role(), "mason")
	var sent := line.sent_to("/role")
	assert_eq(sent.size(), 2)
	assert_eq(sent[0].key, sent[1].key)


func test_a_role_that_was_chosen_without_an_answer_shows_up_later() -> void:
	line.lost_answers = 1
	_choose("mason")
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(client.role(), "")

	line.is_cut = false
	clock.advance(15)
	assert_eq(client.role(), "mason")


func test_a_role_is_there_after_a_restart() -> void:
	await client.choose_role("mason")
	restart()
	assert_eq(client.role(), "")

	await client.sign_in()
	assert_eq(client.role(), "mason")


func test_needs_a_player() -> void:
	server.set_role("mason")
	client.sign_out()

	assert_eq(client.role(), "")
	assert_eq(_missing("mason"), [FourXResult.NOT_SIGNED_IN])
	assert_eq((await client.choose_role("mason")).reason, FourXResult.NOT_SIGNED_IN)


func test_a_pack_without_roles_has_none() -> void:
	var pack := PackInMemory.new({"resources": [], "buildings": []})
	var made := FourXClient.new(FourXFakeServer.new(pack, clock), pack, SessionMemory.new(), clock)
	add_child_autofree(made)

	assert_true((await made.sign_in()).ok)
	assert_eq(made.role_ids(), [])
	assert_eq((await made.choose_role("mason")).reason, "UNKNOWN_ROLE")


func _choose(role_id: String) -> void:
	@warning_ignore("missing_await")
	_keep_result(client.choose_role.bind(role_id))


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _missing(role_id: String) -> Array[String]:
	return reasons(client.missing_for_role(role_id))
