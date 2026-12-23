extends "scenario_test.gd"
## Healing the wounded. In this pack it costs 55 % of the training and takes 110 % of its time: one
## guard is trained for 1 food in 1 second, and one knight for 50 food and a permit in 25.
##
## The way to the cave takes 3 seconds, and to the lair 2. Nobody comes home from there. The
## hospital has 5 places at first and 8 at its next level, and half of the fallen are wounded.


func pack_folder() -> String:
	return "res://tests/content_with_hospital"


func test_heals_some_of_the_wounded() -> void:
	await _start_with_wounded(10)
	assert_eq([client.wounded_of("guard"), client.units_of("guard")], [5, 0])
	var cost := client.cost_of_healing("guard", 4)
	assert_eq([cost.resources, cost.items, cost.seconds], [{"food": 3}, {}, 5])
	var food := client.amount_of("food")
	assert_true((await client.heal("guard", 4)).ok)
	assert_eq(client.amount_of("food"), food - 3)
	assert_eq([client.wounded_of("guard"), client.units_of("guard")], [1, 0])
	assert_eq(client.time_left(client.healing()), 5.0)

	await pass_time(4.9)
	assert_eq(finished().slice(-1), ["cave home"])
	await pass_time(0.1)
	assert_eq(finished().slice(-1), ["healed 4 guard"])
	assert_eq([client.wounded_of("guard"), client.units_of("guard")], [1, 4])
	assert_null(client.healing())

	assert_true((await client.marches.send_to_spawn("cave", {"guard": 4})).ok, "they can march")
	assert_true((await client.heal("guard", 1)).ok)
	await pass_time(2)
	assert_eq([client.wounded_of("guard"), client.units_of("guard")], [0, 1])


## 55 % of 100 food, and 110 % of 50 seconds. Neither is a second or a food more. The permits stay.
func test_takes_a_share_of_the_training_and_no_items() -> void:
	await client.sign_in()
	await client.daily_reward.claim()
	await client.upgrade("hospital")
	await pass_time(5)
	await client.train("knight", 4)
	await pass_time(100)
	await client.marches.send_to_spawn("cave", {"knight": 4})
	await pass_time(6)
	assert_eq([client.wounded_of("knight"), client.items_of("permit")], [2, 0])
	var food := client.amount_of("food")
	assert_true((await client.heal("knight", 2)).ok)
	assert_eq(client.amount_of("food"), food - 55)
	assert_eq(client.time_left(client.healing()), 55.0)


func test_refuses_healing_for_the_reason_the_client_gives() -> void:
	await _start_with_wounded(10)
	await _expect_refusal("heal", ["dragon", 0], "BAD_REQUEST")
	await _expect_refusal("heal", ["guard", 10_001], "BAD_REQUEST")
	await _expect_refusal("heal", ["dragon", 1], "UNKNOWN_UNIT")
	await _expect_refusal("heal", ["guard", 6], "INSUFFICIENT_WOUNDED")
	await _expect_refusal("heal", ["archer", 1], "INSUFFICIENT_WOUNDED")
	await client.heal("guard", 3)
	await _expect_refusal("heal", ["guard", 1], "HEAL_BUSY")
	await _expect_refusal("heal", ["archer", 1], "HEAL_BUSY")
	await pass_time(4)
	assert_true((await client.train("guard", client.amount_of("food"))).ok)
	await _expect_refusal("heal", ["guard", 2], "INSUFFICIENT_RESOURCES")


## Those being healed keep their places, so only one of the new ones finds room. Once they are well,
## the next ones do.
func test_those_being_healed_take_up_room() -> void:
	await _start_with_wounded(12)
	assert_eq(client.wounded_of("guard"), 5)
	await client.train("archer", 16)
	await pass_time(16)
	await client.heal("guard", 5)
	await client.marches.send_to_spawn("lair", {"archer": 8})
	await pass_time(4)
	assert_eq([client.wounded_of("guard"), client.wounded_of("archer")], [0, 0])
	await pass_time(2)
	await client.marches.send_to_spawn("lair", {"archer": 8})
	await pass_time(4)
	assert_eq([client.units_of("guard"), client.wounded_of("archer")], [5, 4])


## Of what ends at one moment, the builds and the healing come first and then the marches, in the
## order in which they left: 8 places, of which 1 is taken, for 5 guards and 2 of 5 archers.
func test_two_marches_a_build_and_healing_that_end_at_one_moment() -> void:
	await _start_with_wounded(10)
	await client.train("guard", 8)
	await pass_time(8)
	await client.train("archer", 8)
	await pass_time(8)
	await client.marches.send_to_spawn("cave", {"guard": 8})
	await pass_time(1)
	await client.heal("guard", 4)
	await client.upgrade("hospital")
	await pass_time(1)
	await client.marches.send_to_spawn("lair", {"archer": 8})
	await pass_time(4)
	assert_eq(finished().slice(-4), ["hospital 2", "healed 4 guard", "cave home", "lair home"])
	assert_eq([client.wounded_of("guard"), client.wounded_of("archer")], [6, 2])
	assert_eq(client.units_of("guard"), 4)


func test_items_end_it_sooner() -> void:
	await _start_with_wounded(10)
	await client.daily_reward.claim()
	await client.heal("guard", 5)
	var healing := client.healing()
	assert_eq(client.time_left(healing), 6.0)
	await _expect_refusal("use_item", ["build-speed-up", 1, healing], "INVALID_TARGET")
	assert_true((await client.use_item("salve", 1, healing)).ok)
	assert_eq(client.time_left(healing), 4.0)
	assert_true((await client.use_item("speed-up", 1, healing)).ok)
	assert_eq(client.time_left(healing), 1.0)
	assert_true((await client.use_item("salve", 2, healing)).ok)
	assert_eq(finished().slice(-1), ["healed 5 guard"])
	assert_eq([client.units_of("guard"), client.items_of("salve")], [5, 1])
	await _expect_refusal("use_item", ["salve", 1, healing], "INVALID_TARGET")

	await client.upgrade("tent")
	await _expect_refusal("use_item", ["salve", 1, client.builds()[0]], "INVALID_TARGET")
	await pass_time(60)
	assert_eq(finished().count("healed 5 guard"), 1)


## The base had these units before, so they are no news to quests, and the inbox has only the march.
func test_nothing_counts_it() -> void:
	await _start_with_wounded(10)
	client.quests.all()
	await pass_time(1)
	assert_eq(client.quests.all()[0].steps[0].progress, 10)
	await client.heal("guard", 5)
	await pass_time(6)
	client.quests.all()
	client.reports.all()
	await pass_time(1)
	assert_eq(client.units_of("guard"), 5)
	assert_eq(client.quests.all()[0].steps[0].progress, 10)
	assert_eq(client.reports.all().size(), 1)


func test_lost_answers_heal_nobody_twice() -> void:
	await _start_with_wounded(10)
	line.lost_answers = 1
	start(client.heal.bind("guard", 3))
	await pass_time(2)
	assert_true(results[0].ok)
	assert_eq([client.healing().count, client.wounded_of("guard")], [3, 2])
	await pass_time(10)
	line.lost_answers = 4
	start(client.heal.bind("guard", 2))
	await pass_time(30)
	assert_true(results[1].ok)
	assert_eq(finished().slice(-2), ["healed 3 guard", "healed 2 guard"])
	assert_eq(finished().count("healed 2 guard"), 1)
	assert_eq([client.units_of("guard"), client.wounded_of("guard")], [5, 0])


func test_tells_once_what_ended_during_a_sleep() -> void:
	await _start_with_wounded(10)
	await client.heal("guard", 5)
	clock.sleep(600)
	skip(600)
	await pass_time(10)
	assert_eq(finished().count("healed 5 guard"), 1)
	assert_eq(client.units_of("guard"), 5)


## The player comes back while it runs. This phone tells its end, although it never gave the order.
func test_healing_that_another_phone_started() -> void:
	await _start_with_wounded(10)
	var other := make_other_phone()
	await other.sign_in()
	await other.heal("guard", 2)
	await pass_time(1)
	assert_eq((await client.heal("guard", 2)).reason, "SESSION_REVOKED")
	assert_false(client.is_signed_in())
	other.free()
	news.clear()
	await client.sign_in()
	assert_eq([client.healing().count, client.wounded_of("guard")], [2, 3])
	assert_eq(client.time_left(client.healing()), 2.0)
	await pass_time(10)
	assert_eq(finished(), ["healed 2 guard"])
	assert_eq(client.units_of("guard"), 2)


## Signs in to a base with a hospital, from which `count` guards have marched to the cave. They are
## the first training in `quests`.
func _start_with_wounded(count: int) -> void:
	await client.sign_in()
	assert_true((await client.upgrade("hospital")).ok)
	assert_true((await client.train("guard", count)).ok)
	await pass_time(maxi(5, count))
	assert_true((await client.marches.send_to_spawn("cave", {"guard": count})).ok)
	await pass_time(6)
