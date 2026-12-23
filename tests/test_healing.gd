extends "support/client_test.gd"
## Healing as a game sees it: what is told about it, and when. The scenarios hold the numbers to the
## engine.

const PackInMemory := preload("support/pack_in_memory.gd")

var results: Array[FourXResult]


func pack_folder() -> String:
	return "res://tests/content_with_hospital"


func before_each() -> void:
	super()
	results = []
	server.set_level("hospital", 1)
	server.set_wounded("guard", 5)
	for item_id: String in ["salve", "speed-up", "build-speed-up"]:
		server.set_items(item_id, 5)
	await client.sign_in()
	news.clear()


func test_the_healed_are_at_home_when_the_job_is_told() -> void:
	var seen: Array = []
	client.healing_finished.connect(
		func(told: FourXHealing) -> void:
			seen.append([told.unit_id, told.count, client.units_of("guard")])
			seen.append(client.healing())
	)
	assert_null(client.healing())
	assert_true((await client.heal("guard", 4)).ok)
	var healing := client.healing()
	assert_eq([healing.unit_id, healing.count, healing.queue()], ["guard", 4, "heal"])
	assert_eq([client.time_left(healing), client.wounded_of("guard")], [5.0, 1])
	assert_eq(client.units_of("guard"), 0)

	line.is_cut = true
	clock.advance(5)
	assert_eq(seen, [["guard", 4, 4], null], "without asking the server")
	assert_eq(client.time_left(healing), 0.0)
	line.is_cut = false
	clock.advance(3600)
	assert_eq(finished(), ["healed 4 guard"])
	assert_eq([client.units_of("guard"), client.wounded_of("guard")], [4, 1])


func test_tells_once_what_ended_while_the_phone_was_asleep() -> void:
	await client.heal("guard", 4)
	let_phone_sleep(3600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(finished(), ["healed 4 guard"])
	clock.advance(3600)
	assert_eq(finished(), ["healed 4 guard"])


func test_a_lost_answer_heals_nobody_twice() -> void:
	line.lost_answers = 1
	_start(client.heal.bind("guard", 4))
	clock.advance(2)
	assert_true(results[0].ok)
	assert_eq([client.healing().count, client.wounded_of("guard")], [4, 1])
	clock.advance(60)
	assert_eq(finished(), ["healed 4 guard"])


## The order ran, its answer got lost, and the job is over when the order is sent again.
func test_tells_a_job_that_was_over_before_its_order_was_answered() -> void:
	line.lost_answers = 4
	_start(client.heal.bind("guard", 4))
	clock.advance(30)
	assert_true(results[0].ok)
	assert_eq(finished(), ["healed 4 guard"])
	assert_eq([client.units_of("guard"), client.wounded_of("guard")], [4, 1])
	clock.advance(60)
	assert_eq(finished(), ["healed 4 guard"])


func test_a_job_that_was_there_at_sign_in_is_told_once() -> void:
	await client.heal("guard", 4)
	restart()
	assert_null(client.healing())
	await client.sign_in()
	assert_eq(client.healing().count, 4)
	clock.advance(60)
	assert_eq(finished(), ["healed 4 guard"])


func test_a_job_that_ended_while_the_game_was_closed_is_not_told() -> void:
	await client.heal("guard", 4)
	restart()
	clock.advance(60)
	await client.sign_in()
	clock.advance(60)
	assert_eq(finished(), [])
	assert_eq(client.units_of("guard"), 4)


func test_the_items_for_it_say_so() -> void:
	server.add_build("hospital", 60, 1)
	await client.heal("guard", 5)
	var healing := client.healing()
	var build := client.builds()[0]
	assert_true(client.find_item("salve").works_on(healing.queue()))
	assert_eq(client.missing_for_item("salve", 1, healing), [])
	assert_eq(client.missing_for_item("speed-up", 1, healing), [])
	assert_eq(reasons(client.missing_for_item("build-speed-up", 1, healing)), ["INVALID_TARGET"])
	assert_eq(reasons(client.missing_for_item("salve", 1, build)), ["INVALID_TARGET"])

	await client.use_item("salve", 1, healing)
	assert_eq(client.time_left(healing), 4.0)
	await client.use_item("speed-up", 2, healing)
	assert_eq(finished(), ["healed 5 guard"])
	assert_eq(reasons(client.missing_for_item("salve", 1, healing)), ["INVALID_TARGET"])


func test_the_healed_can_march() -> void:
	await client.heal("guard", 4)
	assert_eq(client.marches.missing_for_spawn("den", {"guard": 1}).size(), 1)
	clock.advance(5)
	assert_eq(client.marches.missing_for_spawn("den", {"guard": 4}), [])


func test_needs_a_player() -> void:
	client.sign_out()
	assert_null(client.healing())
	assert_eq(reasons(client.missing_for_healing("guard", 1)), [FourXResult.NOT_SIGNED_IN])
	assert_eq((await client.heal("guard", 1)).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(client.cost_of_healing("guard", 4).resources, {"food": 3}, "the pack says it")


func test_the_fake_server_can_be_healing_units() -> void:
	line.has_doorbell = true
	server.add_healing("guard", 3, 60)
	assert_eq([client.healing().count, client.wounded_of("guard")], [3, 5])
	assert_eq(client.time_left(client.healing()), 60.0)
	server.add_healing("archer", 1, 5)
	assert_push_error("is healing units already")
	assert_eq(client.healing().unit_id, "guard")
	assert_eq([client.wounded_of("archer"), client.units_of("archer")], [0, 0])
	clock.advance(60)
	assert_eq(finished(), ["healed 3 guard"])


func test_prepared_healing_can_follow_one_that_is_over() -> void:
	client.sign_out()
	server = FourXFakeServer.new(FourXPackFolder.new(pack_folder()), clock)
	server.add_healing("guard", 3, 5)
	server.skip(60)
	server.add_healing("archer", 1, 60)
	var other := FourXClient.new(server, FourXPackFolder.new(pack_folder()), null, clock)
	add_child_autofree(other)
	await other.sign_in()
	assert_eq([other.units_of("guard"), other.units_of("archer")], [3, 0])
	assert_eq([other.healing().unit_id, other.time_left(other.healing())], ["archer", 60.0])


## Nothing is spent for it, and it is over at once.
func test_a_pack_can_heal_for_nothing() -> void:
	var kinds := {
		"resources": [{"id": "food", "starting": 9, "defaultStorage": 9}],
		"buildings": [],
		"units":
		[{"id": "guard", "trainCost": {"food": 5}, "trainSeconds": 5, "trainedIn": "barracks"}],
		"base": {"heal": {"costPercent": 0, "timePercent": 0}},
	}
	var pack := PackInMemory.new(kinds)
	server = FourXFakeServer.new(pack, clock)
	server.set_wounded("guard", 3)
	var other := FourXClient.new(server, pack, null, clock)
	add_child_autofree(other)
	watch_signals(other)
	await other.sign_in()
	assert_true((await other.heal("guard", 2)).ok)
	assert_null(other.healing())
	assert_eq([other.units_of("guard"), other.wounded_of("guard")], [2, 1])
	assert_true((await other.heal("guard", 1)).ok, "the queue is free at once")
	assert_eq(other.amount_of("food"), 9)
	clock.advance(60)
	assert_signal_emit_count(other, "healing_finished", 2)
	assert_eq(other.units_of("guard"), 3)


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
