extends "scenario_test.gd"
## Quests: what counts for them, their claims, and what the server pays at the start of a day and a
## week.
##
## The scenarios start on a Thursday at midnight. A day starts at 4, and a week on Saturday.

var _start_ms: int


func before_each() -> void:
	await super()
	_start_ms = clock.ticks_ms()


func test_quests_open_one_after_the_other() -> void:
	await client.sign_in()
	await _expect_quest("settle-in", [[0, 1], [0, 2]])
	await _expect_quest("drill", [[0, 3], [0, 9]])
	await _expect_quest("works", [[0, 2], [0, 2], [0, 10], [0, 1]])
	assert_true(_find_quest("works").is_locked)
	await _expect_no_reward("settle-in", 0, "STEP_NOT_REACHED")
	await _expect_no_reward("drill", 0, "QUEST_LOCKED")
	await _expect_no_reward("drill", 2, "UNKNOWN_STEP")
	await _expect_no_reward("drill", -1, "BAD_REQUEST")
	await _expect_no_reward("wand/of ice", 0, "UNKNOWN_QUEST")

	await client.upgrade("storehouse")
	await client.upgrade("barracks")
	await pass_time(10)
	await _expect_quest("settle-in", [[1, 1], [1, 2]])
	await _expect_quest("works", [[1, 2], [0, 2], [0, 10], [0, 1]])
	await pass_time(5)
	await _expect_quest("works", [[2, 2], [0, 2], [0, 10], [0, 1]])
	assert_eq(client.quests.waiting(), 3)
	await client.train("guard", 5)

	# The last claim opens two quests, and counts in one of them.
	assert_eq((await client.quests.claim("settle-in", 1)).reward.items, {"food-crate": 1})
	assert_true(_find_quest("onward").is_locked)
	assert_eq((await client.quests.claim("settle-in", 0)).reward.resources, {"planks": 20})
	assert_false(_find_quest("onward").is_locked)
	await _expect_quest("onward", [[1, 1], [0, 1]])
	await _expect_quest("chest", [[5, 10]])
	await _expect_no_reward("settle-in", 0, "ALREADY_CLAIMED")

	await pass_time(25)
	await _expect_quest("drill", [[5, 3], [6, 9]])
	await client.train("guard", 1)
	await pass_time(5)
	await _expect_quest("drill", [[6, 3], [6, 9]])
	await client.quests.claim("drill", 0)
	await _expect_quest("chest", [[15, 10]])
	assert_eq((await client.quests.claim("chest", 0)).reward.resources, {"gems": 5})
	assert_eq((await client.quests.claim("onward", 0)).reward.resources, {"wood": 50})
	assert_eq(client.amount_of("gems"), 11)


## Both are done after 15 seconds. The barracks were ordered first, so they end first, when the
## quest still waits for the storehouse.
func test_builds_that_end_together_count_one_after_the_other() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	await pass_time(5)
	await client.upgrade("storehouse")
	await pass_time(10)
	assert_eq(finished().size(), 2)
	await _expect_quest("works", [[1, 2], [0, 2], [0, 10], [0, 1]])
	await client.upgrade("farm")
	await pass_time(30)
	await _expect_quest("works", [[1, 2], [0, 2], [0, 10], [0, 1]])


func test_quests_tell_several_buildings_of_one_kind_apart() -> void:
	await client.sign_in()
	await _expect_quest("homestead", [[0, 1], [0, 2]])
	assert_true(_find_quest("homestead").is_locked)
	assert_eq(_find_quest("homestead").missing[0].any_of[0].count, 2)
	await client.upgrade("farm", 0)
	await pass_time(30)
	await _expect_quest("homestead", [[0, 1], [0, 2]])

	# The second farm opens the quest and counts for it.
	await client.upgrade("farm", 1)
	await pass_time(10)
	await _expect_quest("homestead", [[1, 1], [0, 2]])
	assert_false(_find_quest("homestead").is_locked)
	assert_eq(_find_quest("homestead").steps[1].missing[0].any_of[0].count, 2)
	await client.upgrade("farm", 1)
	await pass_time(30)
	await _expect_quest("homestead", [[2, 1], [1, 2]])
	assert_eq((await client.quests.claim("homestead", 0)).reward.resources, {"gems": 3})
	await _expect_no_reward("homestead", 1, "STEP_NOT_REACHED")


func test_quests_count_items_research_and_days() -> void:
	await _start_with_items()
	await client.upgrade("storehouse")
	await client.use_item("speed-up", 1, client.builds()[0])
	await _expect_quest("works", [[0, 2], [0, 2], [0, 10], [0, 1]])
	await client.use_item("speed-up", 2, client.builds()[0])
	await _expect_quest("works", [[1, 2], [2, 2], [0, 10], [0, 1]])
	await client.use_item("food-crate", 2)
	await client.research("logistics")
	await pass_time(10)
	await _expect_quest("works", [[1, 2], [2, 2], [5, 10], [1, 1]])
	await client.research("archery")
	await client.research("counting")
	await client.use_item("speed-up", 2, client.researches()[0])
	await pass_time(60)
	await _expect_quest("works", [[1, 2], [4, 2], [15, 10], [1, 1]])
	assert_eq((await client.quests.claim("works", 3)).reward.resources, {"gems": 100})

	await client.quests.claim("settle-in", 0)
	await client.quests.claim("settle-in", 1)
	await _expect_quest("onward", [[1, 1], [0, 1]])
	await sleep_days(1)
	await client.daily_reward.claim()
	await _expect_quest("onward", [[1, 1], [1, 1]])


## The last guards are ready at the very moment the next day starts, and count there.
func test_the_server_pays_at_the_start_of_a_day() -> void:
	await _start_with_an_open_drill()
	await client.train("guard", 4)
	await pass_time(20)
	assert_true((await client.quests.claim("drill", 0)).ok)
	await _expect_quest("drill", [[4, 3], [6, 9]])
	await client.train("guard", 2)
	await pass_time(10)
	await _expect_quest("drill", [[6, 3], [9, 9]])
	await _expect_quest("chest", [[15, 10]])
	assert_eq(client.amount_of("gems"), 6)

	await pass_time(4 * SECONDS_PER_HOUR - 20 - _seconds_so_far())
	await client.train("guard", 4)
	await pass_time(19.9)
	assert_eq(client.amount_of("gems"), 6)
	await pass_time(0.1)
	assert_eq(client.amount_of("gems"), 13)
	await _expect_quest("drill", [[4, 3], [6, 9]])
	await _expect_quest("chest", [[0, 10]])


## The engine saves the base when it is asked for quests, and adds amounts up from there. It shows
## in the last digit.
func test_amounts_after_questions_about_quests() -> void:
	await client.sign_in()
	await client.upgrade("woodcutter")
	await pass_time(60)
	for second: int in 6:
		await pass_time(1)
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		await until_answered()
		client.quests.is_known()
		await pass_time(0)

	assert_eq(client.amount_of("wood"), 291)


func test_the_server_pays_for_every_day_and_week_that_passed() -> void:
	await _start_with_items()
	await client.upgrade("storehouse")
	await client.upgrade("barracks")
	await pass_time(15)
	await client.research("logistics")
	await pass_time(10)
	await _expect_quest("works", [[2, 2], [0, 2], [5, 10], [1, 1]])

	# It is Thursday, and the week starts on Saturday.
	await sleep_days(1)
	assert_eq(client.amount_of("gems"), 5)
	await _expect_quest("works", [[2, 2], [0, 2], [5, 10], [1, 1]])
	await pass_time(1)
	await sleep_days(2)
	assert_eq(client.amount_of("gems"), 115)
	await _expect_quest("works", [[0, 2], [0, 2], [0, 10], [1, 1]])
	assert_true((await client.quests.claim("works", 3)).ok)
	await sleep_days(15)
	assert_eq(client.amount_of("gems"), 315)


func test_a_claimed_quest_starts_over_on_the_next_day() -> void:
	await _start_with_an_open_drill()
	await client.train("guard", 3)
	await pass_time(15)
	await client.quests.claim("drill", 0)
	await _expect_no_reward("drill", 0, "ALREADY_CLAIMED")
	await sleep_days(1)
	await _expect_no_reward("drill", 0, "STEP_NOT_REACHED")
	await client.train("guard", 3)
	await pass_time(15)
	assert_true((await client.quests.claim("drill", 0)).ok)


## The second claim is answered on the next day, and is about the day before.
func test_a_claim_of_a_step_whose_answer_got_lost_runs_once() -> void:
	await _start_with_an_open_drill()
	line.lost_answers = 1
	start(client.quests.claim.bind("onward", 0))
	await pass_time(1)
	var claim: FourXClaim = results[0]
	assert_eq(claim.reward.resources, {"wood": 50})

	await client.train("guard", 3)
	await pass_time(4 * SECONDS_PER_HOUR - 1 - _seconds_so_far())
	await _expect_quest("drill", [[3, 3], [3, 9]])
	line.lost_answers = 2
	start(client.quests.claim.bind("drill", 0))
	await pass_time(3)
	claim = results[1]
	assert_eq(claim.reward.resources, {"gems": 1})
	await _expect_quest("drill", [[0, 3], [0, 9]])
	assert_false(_find_quest("drill").steps[0].is_claimed)


## Signs in, and claims what comes before the daily drill.
func _start_with_an_open_drill() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	await client.upgrade("barracks")
	await pass_time(15)
	await client.quests.claim("settle-in", 0)
	await client.quests.claim("settle-in", 1)


## Asks like a screen that comes into view. `progress` has a pair for each step: how far the player
## is, and the goal.
func _expect_quest(quest_id: String, progress: Array) -> void:
	client.quests.is_known()
	await pass_time(0)

	var steps := _find_quest(quest_id).steps.map(
		func(step: FourXQuestStep) -> Array: return [step.progress, step.goal]
	)
	assert_eq(steps, progress)


func _expect_no_reward(quest_id: String, step: int, reason: String) -> void:
	assert_eq((await client.quests.claim(quest_id, step)).reason, reason)


func _find_quest(quest_id: String) -> FourXQuest:
	for quest: FourXQuest in client.quests.all():
		if quest.id == quest_id:
			return quest

	return null


## How long the scenario has gone on. Sleep isn't in it.
func _seconds_so_far() -> float:
	return float(clock.ticks_ms() - _start_ms) / HandClock.MS_PER_SECOND
