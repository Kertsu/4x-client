extends "scenario_test.gd"
## The reward that a VIP level gives every day.
##
## Level 1 gives 600 food and a permit, level 2 nothing, and level 3 two gems. The second and the
## third daily reward give 5 points each, which take a player from level 1 to 2 and then to 3.


func test_gives_it_once_a_day() -> void:
	await _start_on_the_first_level()
	await _expect_reward({"food": 600}, true)
	var food := client.amount_of("food")
	assert_true((await client.vip.claim()).ok)
	assert_eq([client.amount_of("food"), client.items_of("permit")], [food + 600, 1])
	assert_false(client.vip.is_waiting())
	assert_eq((await client.vip.claim()).reason, "ALREADY_CLAIMED")

	# The game starts at midnight and its day at 4.
	await pass_time(4 * SECONDS_PER_HOUR - _seconds_played() - 1)
	await _expect_reward({"food": 600}, false)
	await pass_time(1)
	await _expect_reward({"food": 600}, true)
	assert_true((await client.vip.claim()).ok)
	await _expect_reward({"food": 600}, false)
	assert_eq([client.amount_of("food"), client.items_of("permit")], [1000, 2])


func test_a_missed_day_is_gone() -> void:
	await _start_on_the_first_level()
	assert_true((await client.vip.claim()).ok)
	await sleep_days(3)
	await _expect_reward({"food": 600}, true)
	assert_true((await client.vip.claim()).ok)
	assert_eq((await client.vip.claim()).reason, "ALREADY_CLAIMED")
	assert_eq(client.items_of("permit"), 2)


func test_the_level_at_the_claim_counts() -> void:
	await client.sign_in()
	await pass_time(0)
	assert_eq([client.vip.daily_reward(), client.vip.is_waiting()], [null, false])
	assert_eq((await client.vip.claim()).reason, "NO_VIP_DAILY_REWARD")
	await _reach_the_first_level()
	assert_true((await client.daily_reward.claim()).ok)

	await sleep_days(1)
	await _expect_reward({"food": 600}, true)
	await _climb()
	assert_eq([client.vip.level(), client.vip.daily_reward()], [2, null])
	assert_false(client.vip.is_waiting())
	assert_eq((await client.vip.claim()).reason, "NO_VIP_DAILY_REWARD")

	await sleep_days(1)
	await _climb()
	await _expect_reward({"gems": 2}, true)
	var gems := client.amount_of("gems")
	assert_true((await client.vip.claim()).ok)
	assert_eq(client.amount_of("gems"), gems + 2)
	assert_eq(finished().slice(-3), ["vip 1", "vip 2", "vip 3"])


## Also when the new level gives nothing itself: the server looks at the day first.
func test_another_level_gives_nothing_more_that_day() -> void:
	await _start_on_the_first_level()
	assert_true((await client.daily_reward.claim()).ok)
	await sleep_days(1)
	assert_true((await client.vip.claim()).ok)
	await _climb()
	assert_eq(client.vip.level(), 2)
	assert_eq((await client.vip.claim()).reason, "ALREADY_CLAIMED")

	await sleep_days(1)
	await _climb()
	assert_true((await client.vip.claim()).ok)
	assert_eq((await client.vip.claim()).reason, "ALREADY_CLAIMED")


func test_a_claim_whose_answer_got_lost_runs_once() -> void:
	await _start_on_the_first_level()
	line.lost_answers = 1
	start(client.vip.claim)
	await pass_time(1)

	assert_true(results[0].ok)
	assert_false(client.vip.is_waiting())
	assert_eq(client.items_of("permit"), 1)


## The answer comes the next day. It is still about the day before.
func test_a_claim_that_is_answered_on_the_next_day() -> void:
	await _start_on_the_first_level()
	await pass_time(4 * SECONDS_PER_HOUR - _seconds_played() - 1)
	# A read gets a new token first, so that the answers that get lost are those to the claim.
	client.daily_reward.is_known()
	await _expect_reward({"food": 600}, true)
	line.lost_answers = 2
	start(client.vip.claim)
	await pass_time(3)

	assert_true(results[0].ok)
	await _expect_reward({"food": 600}, true)
	assert_eq(client.items_of("permit"), 1)


## The first time there is room for a part of it, and the second time the store has been full for
## hours.
func test_the_report_says_what_came_in() -> void:
	await _start_on_the_first_level()
	await pass_time(400.5)
	var food := client.amount_of("food")
	assert_between(food, 401, 999)
	assert_true((await client.vip.claim()).ok)
	assert_eq(client.amount_of("food"), 1000)
	await sleep_days(1)
	assert_true((await client.vip.claim()).ok)
	var reports := await _claim_reports()
	assert_eq(reports.size(), 2)
	for report: FourXReport in reports:
		assert_eq([report.payload["level"], report.reward.items], [1.0, {"permit": 1}])
	assert_eq(reports[0].reward.resources, {"food": 0})
	assert_almost_eq(reports[1].reward.resources["food"], 1000 - food, 1)
	assert_eq(reports[0].happened_ms, clock.wall_ms())


## The event scores 3 for every claim, times its level.
func test_a_claim_is_a_fact_that_counts() -> void:
	await _start_on_the_first_level()
	await add_event("loyalty", 0)
	assert_true((await client.vip.claim()).ok)
	assert_eq((await client.vip.claim()).reason, "ALREADY_CLAIMED")
	client.events.is_known()
	await pass_time(0)
	assert_eq(client.events.all()[0].points, 3)


## `resources` are those of the reward to show.
func _expect_reward(resources: Dictionary, is_waiting: bool) -> void:
	client.vip.is_waiting()
	await pass_time(0)
	assert_eq(client.vip.daily_reward().resources, resources)
	assert_eq(client.vip.is_waiting(), is_waiting)


func _start_on_the_first_level() -> void:
	await client.sign_in()
	await _reach_the_first_level()


## With three name tags from the quest for a signpost, and two gems that are spent.
func _reach_the_first_level() -> void:
	await client.upgrade("signpost")
	await pass_time(60)
	assert_true((await client.quests.claim("introduce", 0)).ok)
	assert_true((await client.use_item("name-tag", 3)).ok)
	for time: int in 2:
		assert_true((await client.store.buy("crate-deal")).ok)
	await pass_time(0)
	assert_eq([client.vip.level(), client.items_of("permit")], [1, 0])


func _climb() -> void:
	assert_true((await client.daily_reward.claim()).ok)
	await pass_time(0)


func _claim_reports() -> Array[FourXReport]:
	client.reports.is_known()
	await pass_time(0)
	return client.reports.all().filter(
		func(report: FourXReport) -> bool: return report.kind == FourXReport.VIP_DAILY_REWARD
	)


## The scenarios start at midnight.
func _seconds_played() -> float:
	return fposmod(clock.wall_ms() / 1000.0, SECONDS_PER_DAY)
