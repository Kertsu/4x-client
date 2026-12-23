extends "scenario_test.gd"
## Marches against the hostile armies on the map.
##
## The way to the den and to the cave takes 3 seconds from either of the two places for a base, and
## to the lair 2. In the den there is one guard, and in the cave there are two and a carrier.

const DEN := Rect2i(0, 0, 1, 1)
const CAVE := Rect2i(3, 3, 1, 1)


func test_wins_and_comes_home_with_the_reward() -> void:
	await _start_with_guards(client, 4)
	await _look_at(client, DEN)
	var food := client.amount_of("food")
	assert_true((await client.marches.send_to_spawn("den", {"guard": 4})).ok)
	assert_eq(client.units_of("guard"), 0)
	assert_eq(client.marches.travel_seconds(Vector2i(0, 0)), 3)
	assert_eq(client.marches.time_left(client.marches.all()[0]), 3.0)

	await pass_time(3)
	assert_eq(finished().slice(-1), ["den won"])
	var march := client.marches.all()[0]
	assert_eq(march.phase, FourXMarch.RETURNING)
	assert_eq(march.losses, {"guard": 1})
	assert_eq(march.reward.resources, {"food": 30, "planks": 2})
	assert_eq(client.units_of("guard"), 0)
	await _look_at(client, DEN)
	assert_false(client.map.spawns_in(DEN)[0].is_there)

	await pass_time(3)
	assert_eq(finished().slice(-2), ["den won", "den home"])
	assert_eq(client.marches.all()[0].phase, FourXMarch.HOME)
	assert_eq(client.units_of("guard"), 3)
	assert_eq(client.items_of("permit"), 1)
	assert_eq(client.amount_of("planks"), 2)
	assert_between(client.amount_of("food"), food + 36, food + 37)


func test_loses_everybody() -> void:
	await _start_with_guards(client, 1)
	await client.marches.send_to_spawn("cave", {"guard": 1})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["cave lost", "cave home"])
	assert_eq(client.marches.all()[0].losses, {"guard": 1})
	assert_eq(client.marches.all()[0].reward.resources, {})
	assert_eq(client.units_of("guard"), 0)
	await _look_at(client, CAVE)
	assert_true(client.map.spawns_in(CAVE)[0].is_there)


func test_a_draw_leaves_the_army_there() -> void:
	await _start_with_guards(client, 1)
	await client.marches.send_to_spawn("den", {"guard": 1})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["den draw", "den home"])
	assert_eq(client.marches.all()[0].reward.resources, {})
	assert_eq(client.items_of("permit"), 0)
	await _look_at(client, DEN)
	assert_true(client.map.spawns_in(DEN)[0].is_there)


func test_finds_nobody_after_the_army_was_beaten() -> void:
	await _start_with_guards(client, 6)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(1)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(6)
	var expected := ["den won", "den no-target", "den home", "den home"]
	assert_eq(finished().slice(-4), expected)
	assert_eq(client.units_of("guard"), 5)
	assert_eq(client.items_of("permit"), 1)

	# The army is back after a minute, to the second.
	await pass_time(53)
	await client.marches.send_to_spawn("den", {"guard": 5})
	await pass_time(3)
	assert_eq(finished().slice(-1), ["den won"])


func test_is_called_back() -> void:
	await _start_with_guards(client, 2)
	await client.marches.send_to_spawn("den", {"guard": 2})
	await pass_time(2)
	assert_true((await client.marches.recall(client.marches.all()[0])).ok)
	var march := client.marches.all()[0]
	assert_eq([march.phase, march.outcome], [FourXMarch.RETURNING, FourXMarch.RECALLED])
	assert_eq(client.marches.time_left(march), 2.0)
	assert_eq((await client.marches.recall(march)).reason, "MARCH_NOT_RECALLABLE")

	await pass_time(5)
	assert_eq(finished().slice(-1), ["den home"])
	assert_eq(client.units_of("guard"), 2)
	assert_does_not_have(finished(), "den recalled")
	await _look_at(client, DEN)
	assert_true(client.map.spawns_in(DEN)[0].is_there)


func test_is_called_back_before_the_first_step() -> void:
	await _start_with_guards(client, 1)
	await client.marches.send_to_spawn("den", {"guard": 1})
	assert_true((await client.marches.recall(client.marches.all()[0])).ok)
	assert_eq(finished().slice(-1), ["den home"])
	assert_eq(client.units_of("guard"), 1)


func test_can_not_be_called_back_after_it_arrived() -> void:
	await _start_with_guards(client, 2)
	await client.marches.send_to_spawn("den", {"guard": 2})
	await pass_time(3)
	var march := client.marches.all()[0]
	assert_eq((await client.marches.recall(march)).reason, "MARCH_NOT_RECALLABLE")
	await until_answered()
	march.id = "11111111-1111-4111-8111-111111111111"
	assert_eq((await client.marches.recall(march)).reason, "NOT_FOUND")


## Two guards and what the barracks add are a draw in the cave. The research makes it a win.
func test_buildings_and_research_make_an_army_stronger() -> void:
	await _start_with_guards(client, 4)
	await client.research("archery")
	await pass_time(58)
	await client.marches.send_to_spawn("cave", {"guard": 2})
	assert_eq(client.research_level_of("archery"), 0)
	await pass_time(6)
	assert_eq(finished().slice(-3), ["archery 1", "cave draw", "cave home"], "as it left")

	await client.marches.send_to_spawn("cave", {"guard": 2})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["cave won", "cave home"])
	assert_eq(client.units_of("guard"), 1)


## Fourteen carriers beat the cave in one round and lose four, but only with all that adds to them.
func test_a_role_and_a_perk_make_an_army_stronger() -> void:
	await _start_with_strong_carriers()
	await client.marches.send_to_spawn("cave", {"carrier": 14})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["cave won", "cave home"])
	assert_eq(client.units_of("carrier"), 10)


## The perk works for 90 seconds, and the march takes 3. What it had when it left, it keeps.
func test_a_perk_that_ends_on_the_way_still_counts() -> void:
	await _start_with_strong_carriers()
	await pass_time(88)
	await client.marches.send_to_spawn("cave", {"carrier": 14})
	await pass_time(3)
	assert_eq(finished().slice(-2), ["war-drum is over", "cave won"])
	assert_eq(client.marches.all()[0].losses, {"carrier": 4})


func test_a_role_can_let_another_march_leave() -> void:
	await client.sign_in()
	assert_eq(client.marches.limit(), 2)
	await client.choose_role("mason")
	assert_eq(client.marches.limit(), 3)


func test_refuses_a_march_for_the_reason_the_client_gives() -> void:
	await _start_with_guards(client, 9)
	await _expect_refused_march("nowhere", {"guard": 1}, "UNKNOWN_SPAWN")
	await _expect_refused_march("lair", {}, "RALLY_REQUIRED")
	await _expect_refused_march("den", {}, "INVALID_COUNT")
	await _expect_refused_march("den", {"guard": 0}, "INVALID_COUNT")
	await _expect_refused_march("den", {"guard": -1, "dragon": 1}, "UNKNOWN_UNIT")
	await _expect_refused_march("den", {"guard": 1, "archer": 1}, "UNIT_CANNOT_FIGHT")
	await _expect_refused_march("den", {"guard": 8, "carrier": 1}, "INSUFFICIENT_UNITS")
	assert_eq(client.marches.size_limit(), 0)
	await client.research("logistics")
	await pass_time(10)
	assert_eq(client.marches.size_limit(), 6)
	await _expect_refused_march("den", {"guard": 10}, "MARCH_SIZE_EXCEEDED")

	assert_eq(client.marches.limit(), 2)
	await client.marches.send_to_spawn("den", {"guard": 6})
	await pass_time(1)
	await client.marches.send_to_spawn("cave", {"guard": 1})
	await _expect_refused_march("den", {"guard": 7}, "MARCH_LIMIT_REACHED")
	await pass_time(5)
	assert_true((await client.marches.send_to_spawn("cave", {"guard": 2})).ok)


func test_a_lost_answer_sends_no_second_army() -> void:
	await _start_with_guards(client, 4)
	line.lost_answers = 1
	var army: Dictionary[String, int] = {"guard": 2}
	start(client.marches.send_to_spawn.bind("den", army))
	await pass_time(2)
	assert_true(results[0].ok)
	assert_eq(line.sent_to("/marches").size(), 2)
	assert_eq(client.marches.all().size(), 1)
	assert_eq(client.units_of("guard"), 2)


## Nobody hears of it until the phone is awake again, and then of both at once.
func test_tells_after_a_sleep_what_a_march_did() -> void:
	await _start_with_guards(client, 2)
	await client.marches.send_to_spawn("den", {"guard": 2})
	clock.sleep(600)
	skip(600)
	await pass_time(5)
	assert_eq(finished().slice(-2), ["den won", "den home"])
	assert_eq(client.units_of("guard"), 1)
	await pass_time(60)
	assert_eq(finished().count("den home"), 1)


func test_tells_nothing_from_before_the_player_signed_in() -> void:
	await _start_with_guards(client, 4)
	await client.marches.send_to_spawn("den", {"guard": 2})
	await pass_time(1)
	await client.marches.send_to_spawn("cave", {"guard": 2})
	await pass_time(2)
	news.clear()
	restart()
	await client.sign_in()
	assert_eq(client.marches.all()[0].outcome, FourXMarch.WON)
	assert_eq(finished(), [])

	await pass_time(4)
	assert_eq(finished(), ["cave draw", "den home", "cave home"])


## The store is ready while the army is on its way home.
func test_the_reward_finds_the_room_of_a_new_store() -> void:
	await _start_with_guards(client, 3)
	await pass_time(1000)
	assert_eq(client.amount_of("food"), 1000)
	await client.upgrade("storehouse")
	await pass_time(5)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(6)
	assert_eq(finished().slice(-3), ["den won", "storehouse 1", "den home"])
	assert_eq(client.amount_of("food"), 1031)


## Four seconds later there would have been room.
func test_the_reward_does_not_wait_for_a_new_store() -> void:
	await _start_with_guards(client, 3)
	await pass_time(1000)
	await client.upgrade("storehouse")
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(12)
	assert_eq(finished().slice(-3), ["den won", "den home", "storehouse 1"])
	assert_eq(client.amount_of("food"), 1002)


## The engine lets jobs end first.
func test_the_reward_comes_at_the_moment_a_store_is_finished() -> void:
	await _start_with_guards(client, 3)
	await pass_time(1000)
	await client.upgrade("storehouse")
	await pass_time(4)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["storehouse 1", "den home"])
	assert_eq(client.amount_of("food"), 1030)


## Each win brings two and a half planks.
func test_two_wins_bring_all_of_the_reward() -> void:
	await _start_with_guards(client, 4)
	await client.marches.send_to_spawn("den", {"guard": 4})
	await pass_time(63)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(6)
	assert_eq(client.amount_of("planks"), 5)
	assert_eq(client.items_of("permit"), 2)


func test_a_full_store_takes_less() -> void:
	await _start_with_guards(client, 3)
	await pass_time(1000)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(6)
	assert_eq(client.amount_of("food"), 1000)
	assert_eq(client.items_of("permit"), 1)


func test_quests_count_a_beaten_army() -> void:
	await _start_with_guards(client, 6)
	client.quests.all()
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(3)
	client.quests.all()
	await pass_time(0.5)
	assert_eq(_hunt_steps(), [1, 0])
	await client.marches.send_to_spawn("cave", {"guard": 3})
	await pass_time(6)
	client.quests.all()
	await pass_time(0.5)
	assert_eq(_hunt_steps(), [1, 1])


## The game's day starts at four. The army is beaten a second before that, and home two seconds
## after. So the win counts for the old day, and the server pays for it at the end of that.
func test_a_win_counts_for_the_day_on_which_it_was() -> void:
	await _start_with_guards(client, 3)
	var seconds := 4 * SECONDS_PER_HOUR - 30 - 4
	clock.sleep(seconds)
	skip(seconds)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	await client.marches.send_to_spawn("cave", {"guard": 3})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["cave won", "cave home"])
	assert_eq(client.amount_of("gems"), 6)
	client.quests.all()
	await pass_time(0.5)
	assert_eq(_hunt_steps(), [0, 0])


func test_keeps_the_last_marches_that_came_home() -> void:
	await _start_with_guards(client, 1)
	for time: int in 7:
		await client.marches.send_to_spawn("den", {"guard": 1})
		await pass_time(1)
		await client.marches.recall(client.marches.all()[-1])
		await pass_time(2)
	assert_eq(client.marches.all().size(), 5)
	assert_eq(finished().count("den home"), 7)


## The first one arrives first, and the second one looks first.
func test_two_players_at_one_place() -> void:
	var other := join()
	await _start_with_guards(client, 3)
	await _start_with_guards(other.client, 3)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(1)
	await other.client.marches.send_to_spawn("den", {"guard": 3})
	line.is_cut = true
	await pass_time(3)
	assert_eq(finished(other.news).slice(-1), ["den no-target"])
	await _look_at(other.client, DEN)
	assert_between(other.client.map.spawns_in(DEN)[0].seconds_until_back, 55.0, 60.0)
	assert_does_not_have(finished(), "den won")

	line.is_cut = false
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await pass_time(4)
	assert_eq(finished().slice(-2), ["den won", "den home"])
	assert_eq(client.units_of("guard"), 2)
	assert_eq(other.client.units_of("guard"), 3)
	assert_eq(other.client.items_of("permit"), 0)


func test_two_players_share_a_fight_that_takes_two() -> void:
	var other := join()
	await _start_with_guards(client, 1)
	await _start_with_guards(other.client, 3)
	await client.marches.send_to_spawn("cave", {"guard": 1})
	await pass_time(1)
	await other.client.marches.send_to_spawn("cave", {"guard": 3})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["cave lost", "cave home"])
	assert_eq(finished(other.news).slice(-2), ["cave won", "cave home"])
	assert_eq(other.client.units_of("guard"), 1, "the whole army was there again")


## An army that turned around was never there.
func test_a_march_that_was_called_back_leaves_the_army_to_others() -> void:
	var other := join()
	await _start_with_guards(client, 3)
	await _start_with_guards(other.client, 3)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(1)
	await other.client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(1)
	await client.marches.recall(client.marches.all()[0])
	await pass_time(5)
	assert_eq(finished().slice(-1), ["den home"])
	assert_eq(finished(other.news).slice(-2), ["den won", "den home"])


## Fourteen carriers of a raider, right after the war drum was used.
func _start_with_strong_carriers() -> void:
	await client.sign_in()
	await client.daily_reward.claim()
	await client.choose_role("raider")
	await client.upgrade("barracks")
	await client.upgrade("storehouse")
	await pass_time(15)
	await client.train("carrier", 14)
	await pass_time(56)
	await client.use_item("war-drum")


## The server refuses for the first thing that the client said was missing.
func _expect_refused_march(spawn_id: String, army: Dictionary[String, int], reason: String) -> void:
	var missing := client.marches.missing_for_spawn(spawn_id, army)
	var result := await client.marches.send_to_spawn(spawn_id, army)
	assert_eq(result.reason, reason)
	assert_eq(reasons(missing)[0], reason)
	await until_answered()


func _hunt_steps() -> Array[int]:
	for quest: FourXQuest in client.quests.all():
		if quest.id == "hunt":
			return [quest.steps[0].progress, quest.steps[1].progress]

	return []


## Everything the marches are about stands on the diagonal, so it is at the same place in the mirror
## that `transcript.gd` looks into.
func _look_at(player: FourXClient, area: Rect2i) -> void:
	player.map.is_known(area)
	await pass_time(0.5)
