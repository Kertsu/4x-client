extends "scenario_test.gd"
## Who falls in a fight and is only wounded. The pack of these scenarios has hospitals.
##
## The way to the den and to the cave takes 3 seconds, and to the lair 2. In the cave and in the
## lair there are so many that nobody comes home from there. Five guards beat the den.


func pack_folder() -> String:
	return "res://tests/content_with_hospital"


func test_a_share_of_the_fallen_is_wounded_once_the_march_is_home() -> void:
	await _start({"guard": 7}, ["hospital"])
	assert_eq(client.hospital_capacity(), 5)
	await client.marches.send_to_spawn("cave", {"guard": 7})
	await pass_time(3)
	assert_eq(finished().slice(-1), ["cave lost"])
	assert_eq(client.wounded_of("guard"), 0, "not when it fights")
	await pass_time(3)
	assert_eq(client.wounded_of("guard"), 3, "half of 7, rounded down")
	assert_eq(client.units_of("guard"), 0)
	assert_eq(client.marches.all()[0].losses, {"guard": 7})

	var report := await _last_report()
	assert_eq([report.losses, report.wounded], [{"guard": 7}, {"guard": 3}])


func test_a_win_has_wounded_too() -> void:
	await _start({"guard": 5}, ["hospital"])
	await client.marches.send_to_spawn("den", {"guard": 5})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["den won", "den home"])
	var report := await _last_report()
	var fallen: int = report.losses["guard"]
	assert_gt(fallen, 1)
	assert_eq(report.wounded, {"guard": fallen / 2})
	assert_eq(client.units_of("guard"), 5 - fallen, "the wounded aren't at home yet")
	assert_eq(client.wounded_of("guard"), fallen / 2)


func test_everybody_dies_without_a_hospital() -> void:
	await _start({"guard": 4}, [])
	assert_eq(client.hospital_capacity(), 0)
	await client.marches.send_to_spawn("cave", {"guard": 4})
	await pass_time(6)
	assert_eq(client.wounded_of("guard"), 0)
	var report := await _last_report()
	assert_eq([report.losses, report.wounded], [{"guard": 4}, {}])
	assert_does_not_have(report.payload, "wounded")


## Archers are first by their id, although the pack has them last.
func test_the_hospital_is_full_in_the_middle_of_a_unit() -> void:
	await _start({"guard": 8, "archer": 6}, ["hospital"])
	await client.marches.send_to_spawn("cave", {"guard": 8, "archer": 6})
	await pass_time(6)
	assert_eq([client.wounded_of("archer"), client.wounded_of("guard")], [3, 2])
	var report := await _last_report()
	assert_eq(report.wounded, {"archer": 3, "guard": 2})


func test_a_full_hospital_takes_nobody() -> void:
	await _start({"guard": 14}, ["hospital"])
	await client.marches.send_to_spawn("cave", {"guard": 10})
	await pass_time(6)
	assert_eq(client.wounded_of("guard"), 5)
	await client.marches.send_to_spawn("cave", {"guard": 4})
	await pass_time(6)
	assert_eq(client.wounded_of("guard"), 5)
	assert_eq((await _last_report()).wounded, {})


## The share is taken of each unit, and not of all together.
func test_a_single_one_of_each_unit_dies() -> void:
	await _start({"guard": 1, "archer": 1}, ["hospital"])
	await client.marches.send_to_spawn("cave", {"guard": 1, "archer": 1})
	await pass_time(6)
	assert_eq([client.wounded_of("archer"), client.wounded_of("guard")], [0, 0])
	assert_eq((await _last_report()).wounded, {})


## The hospital is ready after the fight, at the very moment at which the march is home.
func test_a_hospital_that_is_finished_on_the_way_home_counts() -> void:
	await _start({"guard": 4}, [])
	await client.marches.send_to_spawn("cave", {"guard": 4})
	await pass_time(1)
	await client.upgrade("hospital")
	await pass_time(5)
	assert_eq(finished().slice(-3), ["cave lost", "hospital 1", "cave home"])
	assert_eq(client.wounded_of("guard"), 2)


func test_a_hospital_that_is_finished_later_does_not_count() -> void:
	await _start({"guard": 4}, [])
	await client.marches.send_to_spawn("cave", {"guard": 4})
	await pass_time(2)
	await client.upgrade("hospital")
	await pass_time(5)
	assert_eq(finished().slice(-2), ["cave home", "hospital 1"])
	assert_eq([client.wounded_of("guard"), client.hospital_capacity()], [0, 5])


## The one that left first finds the room first. Its guards come after the archers by their id. Both
## reports are of one moment, so nobody can say which one is first in the inbox.
func test_two_marches_that_are_home_at_one_moment_share_the_room() -> void:
	await _start({"guard": 8, "archer": 8}, ["hospital"])
	await client.marches.send_to_spawn("cave", {"guard": 8})
	await pass_time(2)
	await client.marches.send_to_spawn("lair", {"archer": 8})
	await pass_time(4)
	assert_eq(finished().slice(-2), ["cave home", "lair home"])
	assert_eq([client.wounded_of("guard"), client.wounded_of("archer")], [4, 1])


## Rooms and percents: 8 + 5 + 2 places, and 62.5 % of the better hospital with 50 % of the tent,
## which is more than all.
func test_all_buildings_together() -> void:
	await _start({"guard": 20}, ["hospital", "tent"])
	await client.upgrade("hospital")
	await client.upgrade("hospital", 1)
	assert_eq(client.hospital_capacity(), 7)
	await pass_time(5)
	assert_eq(client.hospital_capacity(), 15)
	await client.marches.send_to_spawn("cave", {"guard": 7})
	await pass_time(6)
	assert_eq(client.wounded_of("guard"), 7, "nobody dies")
	await client.marches.send_to_spawn("cave", {"guard": 13})
	await pass_time(6)
	assert_eq(client.wounded_of("guard"), 15)


## Of two hospitals the better one says how many are wounded, whatever slot it is in.
func test_the_better_hospital_counts() -> void:
	await _start({"guard": 8}, ["hospital"])
	await client.upgrade("hospital", 1)
	await pass_time(5)
	await client.upgrade("hospital", 1)
	await pass_time(5)
	assert_eq(client.hospital_capacity(), 13)
	await client.marches.send_to_spawn("cave", {"guard": 8})
	await pass_time(6)
	assert_eq(client.wounded_of("guard"), 5, "62.5 % and not 50, or both")


## 10 places, and then 10, 10, 25, 12.5 and 30.2 % more. They add up before anything is rounded.
func test_everything_that_makes_more_room() -> void:
	await _start({}, ["hospital"])
	await client.upgrade("hospital", 1)
	await pass_time(5)
	assert_eq(client.hospital_capacity(), 10)
	await client.upgrade("garden")
	await client.upgrade("garden", 1)
	await pass_time(5)
	assert_eq(client.hospital_capacity(), 12)
	await client.research("bandages")
	await pass_time(5)
	assert_eq(client.hospital_capacity(), 14)
	await client.daily_reward.claim()
	await client.use_item("medal")
	assert_eq(client.hospital_capacity(), 15)
	await client.choose_role("healer")
	assert_eq(client.hospital_capacity(), 18)


## A role takes more than half of the room away. Nobody has to leave, and nobody else gets in.
func test_a_hospital_that_shrinks_keeps_who_is_there() -> void:
	await _start({"guard": 14}, ["hospital"])
	await client.marches.send_to_spawn("cave", {"guard": 8})
	await pass_time(6)
	assert_eq(client.wounded_of("guard"), 4)
	await client.choose_role("raider")
	assert_eq([client.hospital_capacity(), client.wounded_of("guard")], [2, 4])
	await client.marches.send_to_spawn("cave", {"guard": 6})
	await pass_time(6)
	assert_eq(client.wounded_of("guard"), 4)
	assert_eq((await _last_report()).wounded, {})


## The answer that would have told of the return gets lost, and so does the next one. Nobody is
## wounded twice.
func test_lost_answers_around_the_return() -> void:
	await _start({"guard": 6}, ["hospital"])
	await client.marches.send_to_spawn("cave", {"guard": 6})
	await pass_time(5)
	line.lost_answers = 2
	await pass_time(1)
	start(client.upgrade.bind("tent"))
	await pass_time(4)
	assert_true(results[0].ok)
	assert_eq(client.wounded_of("guard"), 3)
	assert_eq(finished().count("cave home"), 1)
	assert_eq((await _last_report()).wounded, {"guard": 3})
	assert_eq(client.reports.all().size(), 1)


func test_tells_after_a_sleep_and_a_restart_who_is_wounded() -> void:
	await _start({"guard": 6}, ["hospital"])
	await client.marches.send_to_spawn("cave", {"guard": 6})
	clock.sleep(600)
	skip(600)
	await pass_time(5)
	assert_eq(client.wounded_of("guard"), 3)
	restart()
	assert_eq([client.wounded_of("guard"), client.hospital_capacity()], [0, 0])
	await client.sign_in()
	assert_eq([client.wounded_of("guard"), client.hospital_capacity()], [3, 5])


## Signs in to a base with these units and with the first level of these buildings.
func _start(army: Dictionary[String, int], building_ids: Array[String]) -> void:
	await client.sign_in()
	for building_id: String in building_ids:
		assert_true((await client.upgrade(building_id)).ok)
	await pass_time(5)
	for unit_id: String in army:
		assert_true((await client.train(unit_id, army[unit_id])).ok)
		await pass_time(army[unit_id])


func _last_report() -> FourXMarchReport:
	client.reports.all()
	await pass_time(0.5)
	return client.reports.all()[0]
