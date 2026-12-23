extends "scenario_test.gd"
## Timed events: when they begin and end, and what scores in them.
##
## No scenario goes on after an event is gone in which something was reached. The engine pays for
## that by itself then, and the fake server doesn't yet.


func test_an_event_comes_runs_ends_and_goes() -> void:
	await client.sign_in()
	await add_event("busy-hands", 100, 160)
	await _look()
	await _expect_change("busy-hands", FourXEvent.UPCOMING, 100, FourXEvent.ACTIVE)
	await _expect_change("busy-hands", FourXEvent.ACTIVE, 60, FourXEvent.ENDED)
	await _expect_change("busy-hands", FourXEvent.ENDED, 600, "")


## The pack gives this one no time to claim, so it is gone when it ends.
func test_an_event_runs_as_long_as_the_pack_says() -> void:
	await client.sign_in()
	await add_event("muster", 0)
	await _look()
	await _expect_change("muster", FourXEvent.ACTIVE, 60, "")


func test_everything_the_client_can_do_scores() -> void:
	await client.sign_in()
	await add_event("busy-hands", 0)
	await _expect_points("busy-hands", 0)
	await client.daily_reward.claim()
	await _expect_points("busy-hands", 1500)
	await client.use_item("food-crate", 3)
	await _expect_points("busy-hands", 1504)
	await client.store.buy("crate-deal")
	await _expect_points("busy-hands", 1654)
	await client.use_item("training-speed-up", 1)
	await _expect_points("busy-hands", 1654)

	# From level 2 on a build is worth more.
	await client.upgrade("storehouse")
	await client.upgrade("barracks")
	await pass_time(15)
	await _expect_points("busy-hands", 1662)
	await client.upgrade("farm")
	await client.train("guard", 5)
	await pass_time(30)
	await _expect_points("busy-hands", 1674)
	await client.research("logistics")
	await pass_time(10)
	await _expect_points("busy-hands", 1704)
	await client.quests.claim("settle-in", 0)
	await _expect_points("busy-hands", 16704)

	var tiers := _find("busy-hands").tiers
	assert_eq(
		tiers.map(func(tier: FourXEventTier) -> Array: return [tier.points, tier.is_reached]),
		[[4, true], [40, true], [50000, false]]
	)
	assert_eq(tiers[1].reward.resources, {"gems": 2})
	assert_eq(tiers[1].reward.items, {"speed-up": 2})


## The barracks are the last thing missing, and count themselves.
func test_nothing_scores_before_the_base_has_what_it_takes() -> void:
	await client.sign_in()
	await add_event("muster", 0, 1000)
	await _look()
	assert_eq(_find("muster").missing.size(), 2)
	await client.upgrade("storehouse")
	await pass_time(10)
	await _expect_points("muster", 0)
	assert_eq(_find("muster").missing.size(), 1)
	assert_eq(_find("muster").missing[0].any_of.size(), 2)

	await client.upgrade("barracks")
	await pass_time(15)
	await _expect_points("muster", 10)
	assert_eq(_find("muster").missing, [])
	assert_eq(_find("muster").tiers, [])
	await client.train("guard", 3)
	await pass_time(15)
	await _expect_points("muster", 13)


## The first moment of an event belongs to it, and its last one doesn't. When a job was ordered
## doesn't matter.
func test_what_ends_while_an_event_runs_scores_in_it() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	await add_event("busy-hands", 10, 25)
	await pass_time(10)
	await _expect_points("busy-hands", 4)
	await client.upgrade("barracks")
	await pass_time(15)
	await _expect_points("busy-hands", 4)
	assert_eq(_find("busy-hands").state, FourXEvent.ENDED)
	assert_eq(client.level_of("barracks"), 1)


## The fight is what counts, and not the way home. The first army arrives after 2 seconds, and the
## second one a second later.
func test_a_beaten_army_scores_when_the_march_arrives() -> void:
	await _start_with_guards(client, 6)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(1)
	await client.marches.send_to_spawn("cave", {"guard": 3})
	await add_event("busy-hands", 0, 3)
	await add_event("busy-hands", 2, 4)
	await pass_time(3)
	await _look()
	assert_eq(_points_of_all(), [["busy-hands", 60], ["busy-hands", 180]])
	await pass_time(3)
	await _look()
	assert_eq(_points_of_all(), [["busy-hands", 60], ["busy-hands", 180]])


func test_events_at_the_same_time_all_count() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	await add_event("busy-hands", 12, 500)
	await add_event("busy-hands", 5, 1000)
	await add_event("muster", 3, 1000)
	await pass_time(11)
	await _look()
	assert_eq(_points_of_all(), [["muster", 0], ["busy-hands", 4], ["busy-hands", 0]])
	await client.upgrade("barracks")
	await pass_time(15)
	await _look()
	assert_eq(_points_of_all(), [["muster", 10], ["busy-hands", 8], ["busy-hands", 4]])


## The event ends and the builds do too, while the player is away.
func test_scores_while_the_player_is_away() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	await client.upgrade("farm")
	await add_event("busy-hands", 5, SECONDS_PER_DAY)
	await sleep_days(1)
	await _expect_points("busy-hands", 13)
	assert_eq(_find("busy-hands").state, FourXEvent.ENDED)


func test_an_order_whose_answer_got_lost_scores_once() -> void:
	await _start_with_items()
	await add_event("busy-hands", 0)
	line.lost_answers = 1
	start(client.use_item.bind("food-crate", 2))
	await pass_time(1)
	assert_true(results[0].ok)
	await _expect_points("busy-hands", 3)


func test_every_player_has_points_of_their_own() -> void:
	await client.sign_in()
	var other := join()
	await other.client.sign_in()
	await add_event("busy-hands", 0)
	await client.upgrade("storehouse")
	await pass_time(10)
	await _expect_points("busy-hands", 4)
	other.client.events.all()
	await pass_time(0)
	assert_eq(other.client.events.all()[0].points, 0)
	assert_eq(other.client.events.all()[0].id, _find("busy-hands").id)

	await other.client.upgrade("farm")
	await pass_time(30)
	other.client.events.all()
	await _expect_points("busy-hands", 4)
	assert_eq(other.client.events.all()[0].points, 9)


## The event is in `state` for `seconds` more, and then in the `next` one, or gone when that is
## empty. The client knows it by itself, and an answer from that very moment says the same.
func _expect_change(template_id: String, state: String, seconds: float, next: String) -> void:
	assert_eq(_find(template_id).state, state)
	assert_eq(client.events.time_left(_find(template_id)), seconds)
	await pass_time(seconds - 0.001)
	assert_eq(_find(template_id).state, state)
	await _read_anew()
	assert_eq(_find(template_id).state, state)

	await pass_time(0.001)
	assert_eq(_state_of(template_id), next)
	await _read_anew()
	assert_eq(_state_of(template_id), next)


func _state_of(template_id: String) -> String:
	var event := _find(template_id)
	return event.state if event else ""


func _expect_points(template_id: String, points: int) -> void:
	await _look()
	assert_eq(_find(template_id).points, points, template_id)


## The template and the points of every event, in the order of the client.
func _points_of_all() -> Array:
	return client.events.all().map(
		func(event: FourXEvent) -> Array: return [event.template_id, event.points]
	)


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	client.events.all()
	await pass_time(0)


func _read_anew() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _look()


func _find(template_id: String) -> FourXEvent:
	for event: FourXEvent in client.events.all():
		if event.template_id == template_id:
			return event

	return null
