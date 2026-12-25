extends "support/client_test.gd"
## Claiming what an event pays, and what the server pays by itself.

## How long the pack leaves to claim after `busy-hands` has ended.
const SECONDS_TO_CLAIM := 600

var events: FourXEvents


func before_each() -> void:
	super()
	events = client.events
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_claims_a_tier_and_everything_is_up_to_date() -> void:
	var event_id := _add_event(100, 45)
	assert_eq(events.waiting(), 2)
	var claim := await events.claim(event_id, 1)
	assert_true(claim.ok)
	assert_eq([claim.reward.resources, claim.reward.items], [{"gems": 2}, {"speed-up": 2}])
	assert_eq([client.amount_of("gems"), client.items_of("speed-up")], [7, 2])
	assert_eq(events.waiting(), 1)
	assert_eq(_tiers(), ["waiting", "claimed", "not reached"])
	assert_eq(
		events.all()[0].tiers.map(func(tier: FourXEventTier) -> int: return tier.index), [0, 1, 2]
	)


## One of a schedule has a colon in it, and a time.
func test_the_id_of_an_event_goes_into_the_address_as_it_is() -> void:
	var event_id := "0b7d7b0e-6c5f-4e0e-9d57-2f6b9f1f7a11:2026-01-01T00:00:00.000Z"
	server._events._runs.clear()
	_add_event(100, 4)
	server._events._runs[0].id = event_id
	server.set_event_points(event_id, 4)
	assert_true((await events.claim(event_id, 0)).ok)
	var sent := line.sent_to("/claim")[0]
	assert_true(sent.path.ends_with("/events/%s/claim" % event_id.uri_encode()))
	assert_eq([sent.body], [{"tier": 0}])
	var id := event_id.get_slice(":", 0)
	var in_capitals := event_id.replace(id, id.to_upper())
	assert_eq((await events.claim(in_capitals, 0)).reason, "ALREADY_CLAIMED")
	assert_eq((await events.claim(event_id.to_lower(), 0)).reason, "UNKNOWN_EVENT")


func test_nothing_is_claimed_without_a_player() -> void:
	client.sign_out()
	assert_eq((await events.claim("any", 0)).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(events.waiting(), 0)


func test_two_taps_claim_once() -> void:
	var event_id := _add_event(100, 4)
	server.answer_delay_seconds = 0.1
	var claims: Array[FourXClaim] = []
	for tap: int in 2:
		_start(func() -> void: claims.append(await events.claim(event_id, 0)))
	clock.advance(5)
	assert_eq(
		claims.map(func(claim: FourXClaim) -> String: return claim.reason), ["", "ALREADY_CLAIMED"]
	)
	assert_eq(client.amount_of("wood"), 350)


func test_a_lost_answer_claims_once() -> void:
	var event_id := _add_event(100, 4)
	line.lost_answers = 1
	var claims: Array[FourXClaim] = []
	_start(func() -> void: claims.append(await events.claim(event_id, 0)))
	clock.advance(5)
	assert_eq(claims[0].reward.resources, {"wood": 50})
	assert_eq(client.amount_of("wood"), 350)


## The client doesn't know yet that the tier is reached, and asks all the same.
func test_the_server_decides_and_not_the_last_answer() -> void:
	var event_id := _add_event(100, 0)
	server.set_event_points(event_id, 4)
	assert_eq(events.waiting(), 0)
	assert_true((await events.claim(event_id, 0)).ok)


func test_a_refusal_brings_the_truth() -> void:
	var event_id := _add_event(100, 4)
	server.set_event_points(event_id, 3)
	assert_eq((await events.claim(event_id, 0)).reason, "TIER_NOT_REACHED")
	assert_eq(events.waiting(), 0)


func test_the_time_to_claim_goes_on_through_every_state() -> void:
	server.add_event("busy-hands", 10, 30)
	_look()
	var event := events.all()[0]
	assert_eq(events.time_to_claim(event), 30.0 + SECONDS_TO_CLAIM)
	clock.advance(20)
	assert_eq(events.time_to_claim(event), 10.0 + SECONDS_TO_CLAIM)
	clock.advance(20)
	assert_eq(events.time_to_claim(event), SECONDS_TO_CLAIM - 10.0)
	clock.advance(SECONDS_TO_CLAIM)
	assert_eq(events.time_to_claim(event), 0.0)


func test_waiting_goes_down_when_an_event_closes_without_a_connection() -> void:
	_add_event(10, 45)
	line.is_cut = true
	clock.advance(10 + SECONDS_TO_CLAIM - 0.001)
	assert_eq(events.waiting(), 2)
	clock.advance(0.001)
	assert_eq(events.waiting(), 0)


func test_the_base_has_what_the_server_paid_without_a_question() -> void:
	_add_event(10, 45)
	clock.advance(10 + SECONDS_TO_CLAIM - 0.001)
	assert_eq(client.amount_of("gems"), 5)
	assert_eq(line.sent.size(), 0)
	clock.advance(0.001)
	assert_eq(client.amount_of("gems"), 7)
	assert_has(news, "changed")
	line.sent.clear()
	clock.advance(200)
	assert_eq(line.sent.size(), 0, "once is enough")


func test_the_base_is_not_read_when_nothing_was_reached() -> void:
	_add_event(10, 3)
	clock.advance(800)
	assert_eq(line.sent.size(), 0)


func test_the_base_is_not_read_when_everything_was_claimed() -> void:
	var event_id := _add_event(10, 4)
	await events.claim(event_id, 0)
	line.sent.clear()
	clock.advance(800)
	assert_eq(line.sent.size(), 0)


## What was ordered can have reached a tier, and nobody has looked since.
func test_the_base_has_what_was_reached_after_the_last_question() -> void:
	server.set_items("food-crate", 5)
	_add_event(10, 0)
	_bring_up_to_date()
	await client.use_item("food-crate", 4)
	line.sent.clear()
	clock.advance(10 + SECONDS_TO_CLAIM)
	assert_eq(client.amount_of("wood"), 350)
	assert_eq(line.sent.size(), 1)


## Somebody asks, but the answer doesn't come before the event closes.
func test_the_base_has_what_was_reached_while_the_events_were_being_read() -> void:
	server.set_items("food-crate", 5)
	_add_event(10, 0)
	_bring_up_to_date()
	await client.use_item("food-crate", 4)
	clock.advance(SECONDS_TO_CLAIM)
	line.silent_path = "/events"
	_look()
	clock.advance(12)
	assert_eq(client.amount_of("wood"), 350)


func test_the_base_is_not_read_for_an_event_that_has_nothing_left() -> void:
	server.set_items("food-crate", 5)
	server.set_amount("food", 0)
	var event_id := _add_event(10, 60_000)
	_bring_up_to_date()
	for tier: int in 3:
		assert_true((await events.claim(event_id, tier)).ok)
	await client.use_item("food-crate", 1)
	line.sent.clear()
	clock.advance(10 + SECONDS_TO_CLAIM)
	assert_eq(line.sent.size(), 0)


## Its answer was seen, so there is no reason to guess any more.
func test_the_base_is_not_read_when_the_player_scored_too_little() -> void:
	server.set_items("food-crate", 5)
	# So the store isn't full before the event closes, which is a reason to read, too.
	server.set_amount("food", 0)
	_add_event(10, 0)
	_bring_up_to_date()
	await client.use_item("food-crate", 1)
	_look()
	line.sent.clear()
	clock.advance(10 + SECONDS_TO_CLAIM)
	assert_eq(line.sent.size(), 0)


## The event is known only just before it closes, and a new list without it is in before the client
## has looked at its alarms again.
func test_a_payment_is_not_forgotten_when_the_event_is_not_listed_any_more() -> void:
	var event_id := server.add_event("busy-hands", -SECONDS_TO_CLAIM, 1.0 - SECONDS_TO_CLAIM)
	server.set_event_points(event_id, 45)
	_look()
	clock.advance(1.5)
	events._keeper.outdate()
	_look()
	assert_eq(events.all(), [])
	clock.advance(5)
	assert_eq(client.amount_of("gems"), 7)


## The server that answers about the events is a little ahead, so it has closed one already. The
## points for a tier came after the last answer, and no answer will ever tell of them.
func test_a_payment_is_not_forgotten_when_the_event_is_closed_there_before_it_is_here() -> void:
	server.set_items("food-crate", 5)
	_add_event(10, 0)
	_bring_up_to_date()
	await client.use_item("food-crate", 4)
	clock.advance(10 + SECONDS_TO_CLAIM - 0.5)
	server._ahead_of_ticks_ms += 1000
	_look()
	server._ahead_of_ticks_ms -= 1000
	assert_eq(events.all(), [])
	clock.advance(6)
	assert_eq(client.amount_of("wood"), 350)


## The event closes while its list is on the way. Then the base comes from a server that is a little
## behind, and is from before the payment.
func test_a_payment_is_not_forgotten_when_the_base_is_from_before_it() -> void:
	server.set_items("food-crate", 5)
	_add_event(10, 0)
	_bring_up_to_date()
	await client.use_item("food-crate", 4)
	clock.advance(10 + SECONDS_TO_CLAIM - 0.1)
	line.seconds_back = 0.15
	server._ahead_of_ticks_ms += 1000
	_look()
	server._ahead_of_ticks_ms -= 2000
	clock.advance(0.3)
	assert_eq(events.all(), [])
	assert_eq(client.amount_of("wood"), 300)
	server._ahead_of_ticks_ms += 1000
	clock.advance(6)
	assert_eq(client.amount_of("wood"), 350)


## The list is read again after the event is gone.
func test_the_base_is_not_read_for_a_screen_that_stays_open() -> void:
	server.set_amount("food", 0)
	_add_event(10, 3)
	for second: int in 700:
		clock.advance(1)
		events.all()
	assert_eq(events.all(), [])
	var base_path := "/bases/%s" % sessions.find_session("line").base_id
	assert_eq(line.sent_to(base_path).size(), 0)


func test_a_payment_comes_after_the_connection_is_back() -> void:
	_add_event(10, 45)
	line.is_cut = true
	clock.advance(10 + SECONDS_TO_CLAIM + 60)
	assert_eq(client.amount_of("gems"), 5)
	line.is_cut = false
	clock.advance(16)
	assert_eq(client.amount_of("gems"), 7)


func test_a_payment_comes_after_a_sleep() -> void:
	_add_event(10, 45)
	let_phone_sleep(24 * 3600)
	clock.advance(6)
	assert_eq(client.amount_of("gems"), 7)
	assert_eq(events.waiting(), 0)


func test_every_event_that_closes_is_paid() -> void:
	_add_event(10, 4)
	_add_event(20, 4)
	clock.advance(10 + SECONDS_TO_CLAIM)
	assert_eq(client.amount_of("wood"), 350)
	clock.advance(10)
	assert_eq(client.amount_of("wood"), 400)


func test_the_inbox_has_the_payment_as_soon_as_somebody_asks() -> void:
	_add_event(10, 45)
	clock.advance(10 + SECONDS_TO_CLAIM - 5)
	client.reports.all()
	clock.advance(5)
	client.reports.all()
	clock.advance(0)
	var report := client.reports.all()[0]
	assert_eq(report.kind, FourXReport.EVENT)
	assert_eq([report.payload["points"], report.payload["tiers"]], [45.0, [0.0, 1.0]])
	assert_eq(report.reward.resources, {"wood": 50, "gems": 2})
	assert_eq(report.reward.items, {"speed-up": 2})


## The next player has the same event, but nothing in it.
func test_a_payment_ends_with_its_player() -> void:
	_add_event(10, 45)
	client.sign_out()
	await client.sign_in()
	line.sent.clear()
	clock.advance(800)
	assert_eq(line.sent.size(), 0)


## Lets `busy-hands` run for so many seconds, with points in it, and looks at it.
func _add_event(ends_in: float, points: int) -> String:
	var event_id := server.add_event("busy-hands", 0, ends_in)
	server.set_event_points(event_id, points)
	events._keeper.outdate()
	_look()
	line.sent.clear()
	return event_id


func _bring_up_to_date() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()


func _look() -> void:
	events.all()
	clock.advance(0)


func _tiers() -> Array:
	return events.all()[0].tiers.map(
		func(tier: FourXEventTier) -> String:
			if tier.is_waiting:
				return "waiting"
			if tier.is_claimed:
				return "claimed"
			return "reached" if tier.is_reached else "not reached"
	)


func _start(call_it: Callable) -> void:
	@warning_ignore("missing_await")
	call_it.call()
