extends "scenario_test.gd"
## VIP: points from purchases, items and the daily reward, and what a level gives.
##
## The ladder needs 5, 8 and 14 points. A gem that is spent gives one, and so does a name tag. The
## second and the third daily reward give 5 each, and then the rewards start over.

const NAME_TAGS := 3


func test_climbs_to_the_last_level_and_goes_on() -> void:
	await client.sign_in()
	await pass_time(0)
	assert_true(client.vip.is_known())
	_expect_standing(0, 0, 5)
	await _spend_four_gems()
	_expect_standing(0, 4, 5)
	assert_eq(finished(), [])

	await _claim_on_the_next_day()
	_expect_standing(0, 4, 5)
	assert_eq(client.daily_reward.next_vip_points(), 5)
	# These points are worth two levels.
	await _claim_on_the_next_day()
	_expect_standing(2, 9, 14)
	assert_eq(finished(), ["vip 2"])
	await _claim_on_the_next_day()
	_expect_standing(3, 14, 0)
	assert_eq([client.vip.last_level(), client.daily_reward.next_vip_points()], [3, 0])
	await _claim_on_the_next_day()
	await _claim_on_the_next_day()
	_expect_standing(3, 19, 0)
	assert_eq(finished(), ["vip 2", "vip 3"])


func test_only_what_is_paid_in_gems_gives_points() -> void:
	await client.sign_in()
	await client.store.buy("weekly-planks")
	await client.store.buy("first-steps")
	await client.store.buy("permit-trade")
	assert_eq((await client.store.buy("first-steps")).reason, "PURCHASE_LIMIT_REACHED")
	await pass_time(0)

	_expect_standing(0, 2, 5)


func test_items_give_points() -> void:
	await _start_with_name_tags()
	await client.store.buy("first-steps")
	await pass_time(0)
	_expect_standing(0, 2, 5)
	assert_eq((await client.use_item("name-tag", NAME_TAGS + 1)).reason, "INSUFFICIENT_ITEMS")
	await until_answered()
	assert_true((await client.use_item("name-tag", 2)).ok)
	await pass_time(0)
	_expect_standing(0, 4, 5)
	assert_eq(client.items_of("name-tag"), 1)

	assert_true((await client.use_item("name-tag")).ok)
	await pass_time(0)
	_expect_standing(1, 5, 8)
	assert_eq(finished().slice(-1), ["vip 1"])


func test_a_level_whose_order_got_no_answer_is_told_once() -> void:
	await client.sign_in()
	await _spend_four_gems()
	await sleep_days(1)
	# A read gets a new token first, so that the answer that gets lost is the one to the claim.
	await client.daily_reward.claim()
	await sleep_days(1)
	client.daily_reward.is_known()
	await pass_time(0)
	line.lost_answers = 1
	start(client.daily_reward.claim)
	await until_answered()
	line.is_cut = true
	await pass_time(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	_expect_standing(0, 4, 5)

	line.is_cut = false
	await pass_time(20)
	_expect_standing(2, 9, 14)
	assert_eq(finished(), ["vip 2"])
	restart()
	await client.sign_in()
	await pass_time(0)
	_expect_standing(2, 9, 14)
	assert_eq(finished(), ["vip 2"])


## Each level says all that it gives, so the last one takes some of it away again.
func test_a_level_gives_queues_and_marches() -> void:
	await client.sign_in()
	await _spend_four_gems()
	assert_eq(client.marches.limit(), 2)
	await _reach_the_second_level()
	assert_eq(client.marches.limit(), 3)
	for building_id: String in ["storehouse", "barracks", "farm"]:
		assert_true((await client.upgrade(building_id)).ok, building_id)

	await _claim_on_the_next_day()
	assert_eq([client.vip.level(), client.marches.limit()], [3, 2])
	await pass_time(60)
	for count: int in 3:
		assert_true((await client.train("guard", 1)).ok)
	assert_eq((await client.train("guard", 1)).reason, "TRAINING_BUSY")


func test_a_level_gives_the_right_to_rename() -> void:
	await _start_with_name_tags()
	await _spend_four_gems()
	client.profile.is_known()
	await pass_time(0)
	assert_eq(reasons(client.profile.missing_for_rename("Rex")), ["RENAME_NOT_ALLOWED"])
	assert_eq((await client.profile.rename("Rex")).reason, "RENAME_NOT_ALLOWED")

	await _reach_the_second_level()
	client.profile.is_known()
	await pass_time(0)

	assert_eq(client.profile.missing_for_rename("Rex"), [])
	assert_true((await client.profile.rename("Rex")).ok)


## Something else is missing for this offer until the storehouse is there.
func test_a_level_opens_an_offer() -> void:
	await client.sign_in()
	await _spend_four_gems()
	await _look_at_the_store()
	assert_eq(client.store.missing_for("patron-deal").size(), 2)
	await _reach_the_second_level()
	await _look_at_the_store()
	assert_eq(client.store.missing_for("patron-deal").size(), 1)
	assert_eq((await client.store.buy("patron-deal")).reason, "OFFER_LOCKED")
	await until_answered()

	await client.upgrade("storehouse")
	await pass_time(10)
	await _look_at_the_store()
	assert_eq(client.store.missing_for("patron-deal"), [])
	assert_true((await client.store.buy("patron-deal")).ok)


## Two guards and what the barracks add are a draw in the cave without the level.
func test_a_level_makes_an_army_stronger() -> void:
	await client.sign_in()
	await _spend_four_gems()
	await client.upgrade("barracks")
	await pass_time(15)
	await client.train("guard", 4)
	await pass_time(20)
	await client.marches.send_to_spawn("cave", {"guard": 2})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["cave draw", "cave home"])

	await _reach_the_second_level()
	await client.marches.send_to_spawn("cave", {"guard": 2})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["cave won", "cave home"])


## The event scores 7 for a level that was reached, times that level. A jump over the first one
## counts once, for the second.
func test_a_level_is_a_fact_that_counts() -> void:
	await client.sign_in()
	await add_event("climb", 0)
	await _spend_four_gems()
	assert_eq(await _points(), 0)
	await _claim_on_the_next_day()
	await _claim_on_the_next_day()
	assert_eq([client.vip.level(), await _points()], [2, 14])
	await _claim_on_the_next_day()
	assert_eq([client.vip.level(), await _points()], [3, 35])


## A jump has one report, for the level it ended at. Points alone have none.
func test_a_level_is_reported() -> void:
	await client.sign_in()
	await _spend_four_gems()
	assert_eq(await _level_reports(), [])
	await _claim_on_the_next_day()
	await _claim_on_the_next_day()
	await _claim_on_the_next_day()
	var reports := await _level_reports()
	assert_eq(
		reports.map(func(report: FourXReport) -> Dictionary: return report.payload),
		[
			{"previousLevel": 2.0, "level": 3.0, "points": 14.0},
			{"previousLevel": 0.0, "level": 2.0, "points": 9.0},
		]
	)
	assert_eq(reports[0].happened_ms, clock.wall_ms())
	assert_eq([reports[0].reward.resources, reports[0].reward.items], [{}, {}])


func _expect_standing(level: int, points: int, next_points: int) -> void:
	assert_eq([client.vip.level(), client.vip.points()], [level, points])
	assert_eq(client.vip.points_for(level + 1), next_points)


func _spend_four_gems() -> void:
	for offer_id: String in ["crate-deal", "crate-deal", "first-steps"]:
		assert_true((await client.store.buy(offer_id)).ok)
		await pass_time(0)


## With the points of four gems.
func _reach_the_second_level() -> void:
	await _claim_on_the_next_day()
	await _claim_on_the_next_day()
	assert_eq(client.vip.level(), 2)


func _claim_on_the_next_day() -> void:
	await sleep_days(1)
	assert_true((await client.daily_reward.claim()).ok)
	await pass_time(0)


## Signs in to a base with name tags, from the quest for a signpost.
func _start_with_name_tags() -> void:
	await client.sign_in()
	await client.upgrade("signpost")
	await pass_time(60)
	assert_true((await client.quests.claim("introduce", 0)).ok)
	assert_eq(client.items_of("name-tag"), NAME_TAGS)


func _look_at_the_store() -> void:
	client.store.is_known()
	await pass_time(0)


func _points() -> int:
	client.events.is_known()
	await pass_time(0)
	return client.events.all()[0].points


func _level_reports() -> Array[FourXReport]:
	client.reports.is_known()
	await pass_time(0)
	return client.reports.all().filter(
		func(report: FourXReport) -> bool: return report.kind == FourXReport.VIP_LEVEL
	)
