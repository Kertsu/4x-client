extends "scenario_test.gd"
## What an event pays: the claims of its tiers, and what the server pays by itself when the time to
## claim is over. The pack leaves 600 seconds for that after `busy-hands`.

## Of an event of a schedule: the id of that, and when the event begins.
const SCHEDULED_ID := "0b7d7b0e-6c5f-4e0e-9d57-2f6b9f1f7a11:2026-01-01T00:00:00.000Z"


func test_a_tier_is_claimed_once_while_the_event_runs_or_after_it() -> void:
	await client.sign_in()
	await add_event("busy-hands", 10, 100)
	await _look()
	assert_eq(client.events.time_to_claim(_event()), 700.0)
	await _expect_refused_claim(0, "EVENT_NOT_STARTED")
	await _expect_refused_claim(3, "EVENT_NOT_STARTED")
	await pass_time(10)
	await _expect_refused_claim(0, "TIER_NOT_REACHED")

	await client.upgrade("storehouse")
	await pass_time(10)
	await _look()
	assert_eq(client.events.waiting(), 1)
	assert_eq((await _claim(0)).reward.resources, {"wood": 50})
	assert_eq(client.amount_of("wood"), 320)
	assert_eq(client.events.waiting(), 0)
	assert_true(_event().tiers[0].is_claimed)
	await _expect_refused_claim(0, "ALREADY_CLAIMED")
	await _expect_refused_claim(1, "TIER_NOT_REACHED")
	await _expect_refused_claim(3, "UNKNOWN_TIER")
	await _expect_refused_claim(-1, "BAD_REQUEST")

	await client.daily_reward.claim()
	await pass_time(100)
	await _look()
	assert_eq([_event().state, client.events.waiting()], [FourXEvent.ENDED, 1])
	var items_before := client.items_of("speed-up")
	var claim := await _claim(1)
	assert_eq([claim.reward.resources, claim.reward.items], [{"gems": 2}, {"speed-up": 2}])
	assert_eq(client.items_of("speed-up"), items_before + 2)


func test_what_is_no_event_is_refused() -> void:
	await client.sign_in()
	await _expect_refusal_of("7d3d1c4e-4a52-4c3e-8f0c-0d6f3f2b9a10", 0, "UNKNOWN_EVENT")
	await _expect_refusal_of(SCHEDULED_ID, 0, "UNKNOWN_EVENT")
	await _expect_refusal_of(SCHEDULED_ID, -1, "BAD_REQUEST")
	await _expect_refusal_of("wand/of ice", 0, "BAD_REQUEST")


## Nobody asks for anything between the last look at the event and the end.
func test_the_server_pays_what_was_not_claimed() -> void:
	await _start_with_two_tiers(60)
	assert_true((await _claim(0)).ok)
	assert_eq(client.amount_of("gems"), 5)
	var event_id := _event().id
	await pass_time(_seconds_to_claim() - 0.001)
	assert_eq(client.amount_of("gems"), 5)
	await pass_time(0.001)
	assert_eq(client.amount_of("gems"), 7)
	assert_eq(client.events.waiting(), 0)
	await _expect_refusal_of(event_id, 1, "EVENT_CLOSED")

	var report := await _payment()
	assert_eq([report.payload["templateId"]], ["busy-hands"])
	assert_eq([report.payload["points"], report.payload["tiers"]], [1504.0, [1.0]])
	assert_eq([report.reward.resources, report.reward.items], [{"gems": 2}, {"speed-up": 2}])


func test_the_server_pays_everything_at_once() -> void:
	await _start_with_two_tiers(60)
	var wood := client.amount_of("wood")
	await pass_time(_seconds_to_claim())
	assert_eq([client.amount_of("wood"), client.amount_of("gems")], [wood + 50, 7])
	var report := await _payment()
	assert_eq([report.payload["tiers"]], [[0.0, 1.0]])
	assert_eq(report.reward.resources, {"wood": 50, "gems": 2})
	await pass_time(1000)
	assert_eq(client.amount_of("gems"), 7)


## The training ends after the last look, and reaches the tier.
func test_the_server_pays_what_was_reached_after_the_last_look() -> void:
	await client.sign_in()
	await add_event("busy-hands", 0, 60)
	await _look()
	await client.upgrade("storehouse")
	await pass_time(659.999)
	assert_eq(client.amount_of("wood"), 270)
	await pass_time(0.001)
	assert_eq(client.amount_of("wood"), 320)


func test_the_server_pays_nothing_for_an_event_without_a_goal_reached() -> void:
	await client.sign_in()
	await add_event("busy-hands", 0, 60)
	await _look()
	line.sent.clear()
	await pass_time(700)
	assert_eq(line.sent.size(), 0)
	await _look()
	assert_eq(client.events.all(), [])
	client.reports.all()
	await pass_time(0)
	assert_eq(client.reports.all(), [])


## The time to claim is over long before the woodcutter has filled the store. Nobody looks until
## then.
func test_after_a_long_sleep_the_payment_comes_before_what_was_produced_later() -> void:
	await client.sign_in()
	await add_event("busy-hands", 0, 100)
	await client.upgrade("woodcutter")
	await _look()
	var closes_ms := _event().closes_ms
	await sleep_days(1)
	assert_eq(client.amount_of("wood"), 1000)
	var report := await _payment()
	assert_eq(report.reward.resources, {"wood": 50})
	assert_eq(report.happened_ms, closes_ms)


## The store is full. The storehouse that ends a moment later comes too late to make room, and the
## event without points in between still shows in the last digit.
func test_the_payment_is_what_there_was_room_for_at_that_moment() -> void:
	await _start_with_a_full_store()
	await add_event("muster", 1, 597)
	await pass_time(595)
	await client.upgrade("storehouse")
	await _sleep(3600)
	var report := await _payment()
	assert_eq([report.payload["tiers"]], [[0.0]])
	assert_eq(report.reward.resources, {"wood": 28})


## The same, but the storehouse is ready at the very moment of the payment.
func test_what_ends_at_the_moment_of_the_payment_comes_before_it() -> void:
	await _start_with_a_full_store()
	await pass_time(590)
	await client.upgrade("storehouse")
	await _sleep(3600)
	assert_eq((await _payment()).reward.resources, {"wood": 50})


func test_a_full_store_takes_less_of_a_claim() -> void:
	await _start_with_a_full_store()
	assert_eq((await _claim(0)).reward.resources, {"wood": 0})
	await _expect_refused_claim(0, "ALREADY_CLAIMED")


func test_a_claim_of_a_tier_whose_answer_got_lost_runs_once() -> void:
	await _start_with_two_tiers(60)
	line.lost_answers = 1
	start(_claim.bind(1))
	await pass_time(1)
	assert_eq(client.amount_of("gems"), 7)
	await pass_time(_seconds_to_claim() - 0.5)
	line.lost_answers = 1
	start(_claim.bind(0))
	await pass_time(3)
	var claims: Array[FourXClaim] = []
	claims.assign(results)
	assert_eq(claims[0].reward.resources, {"gems": 2})
	assert_eq(claims[1].reward.resources, {"wood": 50}, "the event is gone by now")
	assert_eq(client.amount_of("gems"), 7)
	client.reports.all()
	await pass_time(0)
	assert_eq(_payments(), [])


## The tap comes in time, and the server gets it too late.
func test_a_claim_that_comes_too_late_finds_the_reward_in_the_base() -> void:
	await _start_with_two_tiers(60)
	var event_id := _event().id
	await pass_time(_seconds_to_claim() - 0.5)
	line.is_cut = true
	start(client.events.claim.bind(event_id, 1))
	await pass_time(1)
	assert_eq(client.events.waiting(), 0, "also without a connection")
	line.is_cut = false
	await pass_time(5)
	assert_eq(results[0].reason, "EVENT_CLOSED")
	assert_eq(client.amount_of("gems"), 7)
	await _expect_refusal_of(event_id, 9, "EVENT_CLOSED")
	assert_eq([(await _payment()).payload["tiers"]], [[0.0, 1.0]])


func test_every_event_pays_for_itself() -> void:
	await client.sign_in()
	await add_event("busy-hands", 0, 60)
	await add_event("busy-hands", 5, 40)
	await client.upgrade("storehouse")
	await pass_time(10)
	await _look()
	assert_eq(client.events.waiting(), 2)
	await pass_time(630)
	assert_eq(client.amount_of("wood"), 320)
	assert_eq(client.events.waiting(), 1)
	await pass_time(20)
	assert_eq(client.amount_of("wood"), 370)
	client.reports.all()
	await pass_time(0)
	assert_eq(_payments().size(), 2)


func test_what_one_player_claims_the_other_one_still_has() -> void:
	await client.sign_in()
	var other := join()
	await other.client.sign_in()
	await add_event("busy-hands", 0)
	await client.daily_reward.claim()
	await other.client.daily_reward.claim()
	await _look()
	assert_true((await _claim(0)).ok)
	other.client.events.all()
	await pass_time(0)
	assert_eq([client.events.waiting(), other.client.events.waiting()], [1, 2])
	var event := other.client.events.all()[0]
	assert_true((await other.client.events.claim(event.id, 0)).ok)


## An event that ends in `ends_in` seconds, with two tiers reached and seen.
func _start_with_two_tiers(ends_in: float) -> void:
	await client.sign_in()
	await add_event("busy-hands", 0, ends_in)
	await client.daily_reward.claim()
	await client.upgrade("storehouse")
	await pass_time(10)
	await _look()
	assert_eq(client.events.waiting(), 2)


## An event has just ended in which the first tier is reached, and there is no room for its wood.
## The other one ended before and has nothing for the player. The engine doesn't look at that one
## any more when it closes, which shows in the last digit too.
func _start_with_a_full_store() -> void:
	await client.sign_in()
	await client.upgrade("woodcutter")
	await pass_time(2300)
	await add_event("busy-hands", 0, 40)
	await add_event("busy-hands", 20, 36.4)
	await client.upgrade("farm", 1)
	await pass_time(40)
	await _look()
	assert_eq([client.amount_of("wood"), client.events.waiting()], [1000, 1])


func _sleep(seconds: float) -> void:
	clock.sleep(seconds)
	skip(seconds)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	client.events.all()
	await pass_time(0)


func _event() -> FourXEvent:
	return client.events.all()[0]


func _seconds_to_claim() -> float:
	return client.events.time_to_claim(_event())


func _claim(tier: int) -> FourXClaim:
	return await client.events.claim(_event().id, tier)


func _expect_refused_claim(tier: int, reason: String) -> void:
	await _expect_refusal_of(_event().id, tier, reason)


func _expect_refusal_of(event_id: String, tier: int, reason: String) -> void:
	assert_eq((await client.events.claim(event_id, tier)).reason, reason)


## The only report about an event.
func _payment() -> FourXReport:
	client.reports.all()
	await pass_time(0)
	assert_eq(_payments().size(), 1)
	return _payments()[0]


func _payments() -> Array[FourXReport]:
	return client.reports.all().filter(
		func(report: FourXReport) -> bool: return report.kind == FourXReport.EVENT
	)
