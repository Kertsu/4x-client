extends "scenario_test.gd"


func test_gives_a_reward_for_every_day_in_a_row() -> void:
	await client.sign_in()
	await _expect_daily_reward(0, true, {"food": 50})
	var claim := await client.daily_reward.claim()
	assert_eq(claim.reward.resources, {"food": 50})
	assert_eq(client.amount_of("food"), 150)
	await _expect_daily_reward(1, false, {"wood": 200, "gems": 1})

	claim = await client.daily_reward.claim()
	assert_eq(claim.reason, "ALREADY_SIGNED_IN")

	# The game starts at midnight and its day at 4.
	await pass_time(4 * SECONDS_PER_HOUR - 1)
	await _expect_daily_reward(1, false, {"wood": 200, "gems": 1})
	await pass_time(1)
	await _expect_daily_reward(1, true, {"wood": 200, "gems": 1})
	claim = await client.daily_reward.claim()
	assert_eq(claim.reward.resources, {"wood": 200, "gems": 1})
	assert_eq(claim.reward.items, {"permit": 2})
	assert_eq(client.items_of("permit"), 2)
	assert_eq(client.items_of("food-crate"), 5)
	assert_eq(client.amount_of("gems"), 6)

	# The third day only has VIP points, and then the ladder starts over.
	await sleep_days(1)
	await _expect_daily_reward(2, true, {})
	claim = await client.daily_reward.claim()
	assert_true(claim.ok)
	assert_eq(claim.reward.resources, {})
	await _expect_daily_reward(3, false, {"food": 50})


func test_a_missed_day_keeps_the_streak_and_two_end_it() -> void:
	await client.sign_in()
	await client.daily_reward.claim()
	await sleep_days(2)
	await _expect_daily_reward(1, true, {"wood": 200, "gems": 1})
	await client.daily_reward.claim()
	await _expect_daily_reward(2, false, {})

	await sleep_days(3)
	await _expect_daily_reward(0, true, {"food": 50})
	await client.daily_reward.claim()
	await _expect_daily_reward(1, false, {"wood": 200, "gems": 1})


func test_a_daily_reward_for_a_store_that_is_almost_full() -> void:
	await client.sign_in()
	await pass_time(874.5)
	var claim := await client.daily_reward.claim()

	# There was room for 25.5.
	assert_eq(claim.reward.resources, {"food": 25})
	assert_eq(client.amount_of("food"), 1000)


func test_a_claim_whose_answer_got_lost_runs_once() -> void:
	await client.sign_in()
	await until_answered()
	line.lost_answers = 1
	start(client.daily_reward.claim)
	await pass_time(1)

	var claim: FourXClaim = results[0]
	assert_true(claim.ok)
	assert_eq(claim.reward.resources, {"food": 50})
	assert_eq(client.amount_of("food"), 151)
	assert_eq(client.daily_reward.streak(), 1)


## The answer comes the next day. It is still about the day before.
func test_a_claim_that_is_answered_on_the_next_day() -> void:
	await client.sign_in()
	await pass_time(4 * SECONDS_PER_HOUR - 1)
	await _expect_daily_reward(0, true, {"food": 50})
	line.lost_answers = 2
	start(client.daily_reward.claim)
	await pass_time(3)

	var claim: FourXClaim = results[0]
	assert_true(claim.ok)
	await _expect_daily_reward(1, true, {"wood": 200, "gems": 1})


## Asks like a screen that comes into view: once, and again when there is an answer.
func _expect_daily_reward(streak: int, is_waiting: bool, resources: Dictionary) -> void:
	client.daily_reward.is_known()
	await pass_time(0)

	assert_true(client.daily_reward.is_known())
	assert_eq(client.daily_reward.streak(), streak)
	assert_eq(client.daily_reward.is_waiting(), is_waiting)
	assert_eq(client.daily_reward.next_reward().resources, resources)
