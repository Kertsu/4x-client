extends "scenario_test.gd"
## What makes marches carry more and gather faster, and what counts the haul. The pack of these
## scenarios has percents that aren't whole numbers.
##
## The way to the orchard takes 3 seconds from either of the two places for a base, and to the
## puddle and the grove 2. In the orchard is food, in the puddle 7.5 of it, and in the grove wood. A
## guard carries 5, a carrier 2.7 and a scout nothing.


func pack_folder() -> String:
	return "res://tests/content_with_nodes"


## 15 % more than 100 is a hair less than 115 in the engine's numbers, and it rounds down.
func test_a_role_makes_an_army_carry_more_and_gather_faster() -> void:
	await _start({"guard": 20}, "hauler")
	assert_eq(client.marches.capacity_of({"guard": 20}), 114)
	assert_eq(client.marches.capacity_of({"guard": 6}), 34)
	await client.marches.send_to_node("grove", {"guard": 20})
	await pass_time(2)
	var march := client.marches.all()[0]
	assert_almost_eq(client.marches.time_left(march), 52.273, 0.0001)
	await pass_time(20)
	assert_eq(client.marches.gathered_by(march), 44)
	await pass_time(33)
	assert_eq(finished().slice(-1), ["grove gathered 114"])
	await pass_time(3)
	assert_eq(client.amount_of("wood"), 100, "the store has no room for more")


## It gathers food faster than anything else.
func test_an_effect_can_be_for_one_resource() -> void:
	await _start({"guard": 3, "carrier": 7}, "reaper")
	var army: Dictionary[String, int] = {"guard": 3, "carrier": 7}
	assert_eq(client.marches.capacity_of(army), 36)
	await client.marches.send_to_node("orchard", army)
	await pass_time(13)
	assert_eq(client.marches.gathered_by(client.marches.all()[0]), 20)
	assert_true((await client.marches.recall(client.marches.all()[0])).ok)
	assert_eq(finished().slice(-1), ["orchard gathered 20"])
	await pass_time(3)
	await client.marches.send_to_node("grove", {"guard": 3})
	await pass_time(8)
	assert_eq(client.marches.gathered_by(client.marches.all()[-1]), 13)
	await pass_time(4)
	assert_eq(finished().slice(-2), ["grove gathered 16", "grove home"])


func test_everything_the_base_has_adds_up() -> void:
	await _start({"guard": 4, "carrier": 9}, "hauler")
	await client.upgrade("stable", 0)
	await client.upgrade("stable", 1)
	await client.research("carts")
	await client.daily_reward.claim()
	var army: Dictionary[String, int] = {"guard": 4, "carrier": 9}
	await client.marches.send_to_node("grove", army)
	await pass_time(0.5)
	assert_eq(client.marches.capacity_of(army), 56, "15 % of the role and 12.5 % of VIP")
	await pass_time(5.5)
	assert_eq(client.marches.capacity_of(army), 66, "and two stables and the research")

	# That one left before, so it carries and gathers like then.
	assert_eq(client.marches.gathered_by(client.marches.all()[0]), 8)
	await pass_time(30)
	assert_eq(finished().slice(-2), ["grove gathered 56", "grove home"])
	await client.marches.send_to_node("grove", army)
	await pass_time(12)
	assert_eq(client.marches.gathered_by(client.marches.all()[-1]), 30)
	await pass_time(20)
	assert_eq(finished().slice(-2), ["grove gathered 66", "grove home"])


## The role takes all of the speed, but the engine always leaves a hundredth of it.
func test_nothing_makes_an_army_slower_than_a_hundredth() -> void:
	await _start({"guard": 1}, "sloth")
	await client.marches.send_to_node("orchard", {"guard": 1})
	await pass_time(3)
	assert_almost_eq(client.marches.time_left(client.marches.all()[0]), 360.0, 0.01)
	await pass_time(100)
	assert_eq(client.marches.gathered_by(client.marches.all()[0]), 1)
	await client.marches.recall(client.marches.all()[0])
	assert_eq(finished().slice(-1), ["orchard gathered 1"])


func test_an_army_that_can_carry_nothing_turns_around_at_once() -> void:
	await _start({"scout": 2, "guard": 1}, "")
	assert_eq(client.marches.capacity_of({"scout": 2}), 0)
	assert_eq(client.marches.missing_for_node("grove", {"scout": 2}), [])
	await client.marches.send_to_node("grove", {"scout": 2})
	await pass_time(1)
	await client.marches.send_to_node("grove", {"guard": 1})
	await pass_time(1)
	assert_eq(finished().slice(-2), ["grove gathering", "grove gathered 0"])
	assert_eq(client.marches.all()[0].phase, FourXMarch.RETURNING)
	await pass_time(2)
	assert_eq(finished().slice(-2), ["grove gathering", "grove home"], "the other finds it free")


func test_a_role_can_take_all_an_army_carries() -> void:
	await _start({"guard": 3}, "idler")
	assert_eq(client.marches.capacity_of({"guard": 3}), 0)
	await client.marches.send_to_node("orchard", {"guard": 3})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["orchard gathered 0", "orchard home"])


## The half that is left is too little for anybody, so it counts as empty.
func test_less_than_one_is_nothing() -> void:
	await _start({"guard": 4}, "")
	await client.marches.send_to_node("puddle", {"guard": 2})
	await pass_time(11.5)
	assert_eq(finished().slice(-1), ["puddle gathered 7"])
	await client.marches.send_to_node("puddle", {"guard": 1})
	await pass_time(2)
	assert_has(finished(), "puddle no-target")
	await pass_time(18)
	await client.marches.send_to_node("puddle", {"guard": 1})
	await pass_time(12)
	assert_eq(finished().slice(-2), ["puddle gathered 5", "puddle home"])


## What a garden makes in the meantime isn't a whole number, so what the store has room for isn't
## one either.
func test_the_haul_finds_the_room_that_is_left() -> void:
	await _start({"guard": 20}, "")
	await client.upgrade("garden")
	await pass_time(1)
	for time: int in 2:
		await client.marches.send_to_node("orchard", {"guard": 10})
		await pass_time(42.3)
	assert_eq(finished().slice(-2), ["orchard gathered 50", "orchard home"])
	client.reports.all()
	await pass_time(0.5)
	var reward: Dictionary = client.reports.all()[0].payload["reward"]
	var added: float = reward["food"]
	assert_between(added, 40.0, 49.0)
	assert_eq(client.amount_of("food"), 600)


## Both count all of it, also what the store had no room for, once it is home. So it is in an event
## that begins while the march walks home.
func test_quests_and_events_count_the_haul() -> void:
	await _start({"guard": 24}, "")
	await add_event("gold-rush", 61)
	await client.marches.send_to_node("grove", {"guard": 23})
	await pass_time(60)
	assert_eq(finished().slice(-1), ["grove gathered 115"])
	assert_eq(await _points(), [0, 0, 0])
	await pass_time(3)
	assert_eq(client.amount_of("wood"), 100)
	assert_eq(await _points(), [115, 0, 33])
	await client.marches.send_to_node("puddle", {"guard": 1})
	await pass_time(11)
	assert_eq(await _points(), [115, 1, 33])


func _start(army: Dictionary[String, int], role_id: String) -> void:
	await client.sign_in()
	if role_id:
		assert_true((await client.choose_role(role_id)).ok)
	for unit_id: String in army:
		assert_true((await client.train(unit_id, army[unit_id])).ok)
		await pass_time(army[unit_id])
	await pass_time(1)


## Both steps of the quest and the event.
func _points() -> Array[int]:
	client.quests.all()
	client.events.all()
	await pass_time(0.5)
	var steps := client.quests.all()[0].steps
	return [steps[0].progress, steps[1].progress, client.events.all()[0].points]
