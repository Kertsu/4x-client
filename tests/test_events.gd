extends "support/client_test.gd"
## Timed events: asking and listening, and being right after everything else a game does.

const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const SECONDS_PER_DAY := 24 * 3600

## How long the pack leaves to claim after `busy-hands` has ended.
const SECONDS_TO_CLAIM := 600

var events: FourXEvents


func before_each() -> void:
	super()
	events = client.events
	events.changed.connect(_note.bind("events"))
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_knows_nothing_until_the_server_has_answered() -> void:
	server.add_event("busy-hands")
	assert_false(events.is_known())
	assert_eq(events.all(), [])

	clock.advance(0)
	assert_eq(news, ["events"])
	assert_true(events.is_known())
	assert_eq(events.all().size(), 1)


func test_the_list_fits_a_typed_variable_also_when_nothing_is_known() -> void:
	var before_the_answer := events.all()
	assert_eq(before_the_answer.size(), 0)
	client.sign_out()
	var signed_out: Array[FourXEvent] = events.all()
	assert_eq(signed_out.size(), 0)


func test_says_what_an_event_is_like() -> void:
	var event_id := server.add_event("busy-hands", 0, 100)
	server.set_event_points(event_id, 45)
	_look()
	var event := events.all()[0]
	assert_eq([event.id, event.template_id], [event_id, "busy-hands"])
	assert_eq([event.state, event.points, event.missing], [FourXEvent.ACTIVE, 45, []])
	assert_eq(events.time_left(event), 100.0)
	assert_eq(
		event.tiers.map(func(tier: FourXEventTier) -> Array: return [tier.points, tier.is_reached]),
		[[4, true], [40, true], [50000, false]]
	)
	assert_eq(event.tiers[0].reward.resources, {"wood": 50})


func test_an_event_goes_on_by_the_clock_without_a_connection() -> void:
	server.add_event("busy-hands", 10, 30)
	_look()
	line.is_cut = true
	_expect_state(FourXEvent.UPCOMING, 10)
	clock.advance(9.999)
	_expect_state(FourXEvent.UPCOMING, 0.001)
	clock.advance(0.001)
	_expect_state(FourXEvent.ACTIVE, 20)
	clock.advance(19.999)
	_expect_state(FourXEvent.ACTIVE, 0.001)
	clock.advance(0.001)
	_expect_state(FourXEvent.ENDED, SECONDS_TO_CLAIM)
	clock.advance(SECONDS_TO_CLAIM - 0.001)
	_expect_state(FourXEvent.ENDED, 0.001)
	clock.advance(0.001)
	assert_eq(events.all(), [])


func test_an_event_goes_on_while_the_phone_sleeps() -> void:
	server.add_event("busy-hands", 3600, 7200)
	_look()
	let_phone_sleep(3600)
	_show_for(6)
	_expect_state(FourXEvent.ACTIVE, 3594)
	let_phone_sleep(3594)
	_show_for(6)
	_expect_state(FourXEvent.ENDED, SECONDS_TO_CLAIM - 6)
	let_phone_sleep(SECONDS_TO_CLAIM)
	_show_for(6)

	assert_eq(events.all(), [])


func test_the_time_left_of_an_event_from_before_goes_on() -> void:
	server.add_event("busy-hands", 10, 30)
	_look()
	var event := events.all()[0]
	clock.advance(4)
	assert_eq(events.time_left(event), 6.0)
	clock.advance(7)
	assert_eq(events.time_left(event), 0.0)
	client.sign_out()
	assert_eq(events.time_left(event), 0.0)


func test_shows_points_soon_after_an_order() -> void:
	server.set_items("speed-up", 5)
	server.set_level("storehouse", 1)
	server.add_event("busy-hands")
	_show_for(1)
	await client.use_item("food-crate", 1)
	_look()
	assert_eq(_points(), 0, "there was none to use")
	server.set_items("food-crate", 5)
	await client.use_item("food-crate", 4)
	_look()
	assert_eq(_points(), 6)

	await client.store.buy("crate-deal")
	_look()
	assert_eq(_points(), 156)
	await client.daily_reward.claim()
	_look()
	assert_eq(_points(), 1656)
	await client.quests.claim("settle-in", 0)
	_look()
	assert_eq(_points(), 16656)


func test_shows_points_soon_after_a_job_has_ended() -> void:
	server.add_event("busy-hands")
	server.add_build("storehouse", 3)
	server.add_training("guard", 6, 5)
	server.add_research("archery", 7)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_show_for(2.75)
	assert_eq(_points(), 0)
	_show_for(0.5)
	assert_eq(_points(), 4)
	_show_for(2)
	assert_eq(_points(), 8)
	_show_for(2)
	assert_eq(_points(), 38)
	assert_true(events.all()[0].tiers[0].is_reached)


func test_shows_points_soon_after_a_march_has_arrived() -> void:
	server.set_units("guard", 6)
	server.add_event("busy-hands")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await client.marches.send_to_spawn("den", {"guard": 6})
	_show_for(2.75)
	assert_eq(_points(), 0)
	_show_for(0.5)

	assert_eq(_points(), 60)


## The base comes from a server whose clock is right, and the events from one that is behind.
func test_shows_a_build_soon_after_a_server_that_is_behind_did_not_count_it() -> void:
	server.add_event("busy-hands")
	await client.upgrade("storehouse")
	clock.advance(10)
	server._ahead_of_ticks_ms -= 300
	_look()
	server._ahead_of_ticks_ms += 300
	assert_eq(_points(), 0)
	_show_for(5.5)

	assert_eq(_points(), 4)


## It may have run all the same.
func test_reads_again_after_an_order_without_an_answer() -> void:
	server.set_items("food-crate", 5)
	server.add_event("busy-hands")
	_look()
	line.lost_answers = 1
	_start(client.use_item.bind("food-crate", 2))
	line.is_cut = true
	_show_for(31)
	assert_eq(_points(), 0)
	line.is_cut = false
	_show_for(16)

	assert_eq(_points(), 3)


func test_a_level_that_is_reached_is_not_missing_any_more_without_a_connection() -> void:
	server.set_level("barracks", 1)
	server.add_build("storehouse", 5)
	server.add_event("muster", 0, 100)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	assert_eq(events.all()[0].missing[0].any_of[0].id, "storehouse")
	line.is_cut = true
	clock.advance(4.9)
	assert_eq(events.all()[0].missing.size(), 1)
	clock.advance(0.1)

	assert_eq(events.all()[0].missing, [])


## Nothing tells the client about it.
func test_shows_a_new_event_within_a_minute_without_asking_all_the_time() -> void:
	_show_for(5)
	server.add_event("busy-hands")
	assert_eq(events.all(), [])
	_show_for(56)
	assert_eq(events.all().size(), 1)
	_show_for(600)

	assert_between(_reads(), 10, 13)


func test_shows_what_the_fake_server_is_told_to_do_at_once() -> void:
	line.has_doorbell = true
	_look()
	var event_id := server.add_event("busy-hands")
	_look()
	assert_eq(_points(), 0)
	server.set_event_points(event_id, 5)
	_look()

	assert_eq(_points(), 5)


func test_a_change_of_state_reads_nothing() -> void:
	server.add_event("busy-hands", 10, 20)
	_look()
	_show_for(30)

	assert_eq(events.all()[0].state, FourXEvent.ENDED)
	assert_eq(_reads(), 1)


func test_sends_nothing_while_nobody_asks() -> void:
	server.add_event("busy-hands")
	server.add_build("storehouse", 5)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(10)
	await client.upgrade("farm")
	clock.advance(3 * SECONDS_PER_DAY)

	assert_eq(_reads(), 0)


func test_the_same_event_can_run_twice() -> void:
	var later := server.add_event("busy-hands", 20, 100)
	var sooner := server.add_event("busy-hands", 10, 100)
	_look()

	assert_eq(events.all().map(func(event: FourXEvent) -> String: return event.id), [sooner, later])


func test_what_a_game_does_with_the_list_changes_nothing() -> void:
	server.add_event("busy-hands")
	_look()
	events.all().clear()

	assert_eq(events.all().size(), 1)


func test_a_server_without_events_has_none() -> void:
	await _play_on({})
	_look()

	assert_true(events.is_known())
	assert_eq(events.all(), [])


## The game and the server aren't updated at the same moment.
func test_shows_an_event_that_the_game_does_not_have() -> void:
	var rules := [{"on": "building.upgraded", "points": 7}]
	await _play_on({"events": [{"id": "new one", "durationSeconds": 60, "rules": rules}]})
	server.add_event("new one")
	server.add_build("hall", 5)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_show_for(6)

	assert_eq(events.all()[0].template_id, "new one")
	assert_eq(_points(), 7)


func test_knows_nothing_of_the_player_before() -> void:
	server.add_event("busy-hands")
	_look()
	client.sign_out()
	assert_false(events.is_known())
	assert_eq(events.all(), [])


## Signs in on another server, whose pack has a hall and `more`. The game keeps its own pack.
func _play_on(more: Dictionary) -> void:
	var kinds := {
		"resources": [{"id": "food", "defaultStorage": 100}],
		"buildings": [{"id": "hall", "levels": [{"buildSeconds": 1}]}],
	}
	client.sign_out()
	server = FourXFakeServer.new(PackInMemory.new(kinds.merged(more)), clock)
	line.switch_to(server)
	await client.sign_in()


func _start(call_it: Callable) -> void:
	@warning_ignore("missing_await")
	call_it.call()


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	events.all()
	clock.advance(0)


## Asks four times a second, like a screen that is shown.
func _show_for(seconds: float) -> void:
	events.all()
	for quarter: int in int(seconds * 4):
		clock.advance(0.25)
		events.all()


## The only event is in this state, for so many seconds more.
func _expect_state(state: String, seconds: float) -> void:
	assert_eq(events.all()[0].state, state)
	assert_eq(events.time_left(events.all()[0]), seconds)


func _points() -> int:
	return events.all()[0].points


## Reads of the events.
func _reads() -> int:
	return line.sent_to("/events").size()
