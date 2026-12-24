extends "support/client_test.gd"
## The reward that a VIP level gives every day: showing it, claiming it, and a new day.
##
## In the pack, level 1 gives 600 food and a permit, level 2 nothing, and level 3 two gems.

const ForgetfulServer := preload("support/forgetful_server.gd")
const PackInMemory := preload("support/pack_in_memory.gd")

const SECONDS_PER_HOUR := 3600
const SECONDS_PER_DAY := 24 * SECONDS_PER_HOUR

## The tests start at midnight, and the pack's day at 4.
const SECONDS_TO_NEXT_DAY := 4 * SECONDS_PER_HOUR

var vip: FourXVip
var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	vip = client.vip
	server.set_vip_level(1)


func test_knows_nothing_until_the_server_has_answered() -> void:
	assert_eq([vip.daily_reward(), vip.is_waiting()], [null, false])
	line.seconds_back = 1
	_start(client.sign_in)
	clock.advance(2.5)
	assert_true(client.is_signed_in())
	assert_eq([vip.daily_reward(), vip.is_waiting()], [null, false])
	clock.advance(1)
	assert_eq(vip.daily_reward().resources, {"food": 600})
	assert_true(vip.is_waiting())

	client.sign_out()
	assert_eq([vip.daily_reward(), vip.is_waiting()], [null, false])


func test_shows_what_the_level_gives() -> void:
	await client.sign_in()
	var shown: Array = []
	for level: int in 4:
		_put_on_level(level)
		var reward := vip.daily_reward()
		shown.append([reward.resources, reward.items] if reward else [])
		assert_eq(vip.is_waiting(), reward != null)

	assert_eq(shown, [[], [{"food": 600}, {"permit": 1}], [], [{"gems": 2}, {}]])


func test_everything_is_up_to_date_when_the_claim_gives_its_result() -> void:
	await client.sign_in()
	line.seconds_back = 1
	line.sent.clear()
	_start(vip.claim)
	clock.advance(2.9)
	assert_eq(results, [])

	clock.advance(0.1)
	assert_true(results[0].ok)
	assert_eq([results[0].reason, vip.is_waiting()], ["", false])
	assert_eq(vip.daily_reward().resources, {"food": 600}, "it is still what the level gives")
	assert_eq([client.amount_of("food"), client.items_of("permit")], [703, 1])
	assert_eq(line.sent.size(), 3)


func test_can_not_claim_without_signing_in() -> void:
	assert_eq((await vip.claim()).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(line.sent, [])


func test_a_second_tap_gives_nothing_more() -> void:
	await client.sign_in()
	server.answer_delay_seconds = 1
	_start(vip.claim)
	_start(vip.claim)
	clock.advance(20)

	assert_true(results[0].ok)
	assert_eq(results[1].reason, "ALREADY_CLAIMED")
	assert_eq(client.items_of("permit"), 1)


func test_a_lost_answer_gives_nothing_more() -> void:
	await client.sign_in()
	line.lost_answers = 1
	_start(vip.claim)
	clock.advance(1)

	assert_true(results[0].ok)
	assert_false(vip.is_waiting())
	assert_eq(client.items_of("permit"), 1)


func test_a_claim_that_got_no_answer_shows_up_later() -> void:
	await client.sign_in()
	line.lost_answers = 1
	_start(vip.claim)
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)

	line.is_cut = false
	clock.advance(15)
	assert_false(vip.is_waiting())
	assert_eq(client.items_of("permit"), 1)


func test_a_refused_claim_is_up_to_date_too() -> void:
	await client.sign_in()
	server.set_vip_level(2)
	assert_true(vip.is_waiting())

	var result := await vip.claim()
	assert_eq([result.ok, result.reason], [false, "NO_VIP_DAILY_REWARD"])
	assert_ne(result.message, "")
	assert_eq([vip.level(), vip.daily_reward(), vip.is_waiting()], [2, null, false])


func test_a_new_day_opens_it_while_the_game_is_open() -> void:
	await client.sign_in()
	await vip.claim()
	clock.advance(SECONDS_TO_NEXT_DAY - 1)
	line.sent.clear()
	_show_for(0.75)
	assert_false(vip.is_waiting())
	assert_eq(_reads(), 0)

	_show_for(1)
	assert_true(vip.is_waiting())
	assert_eq(_reads(), 1)
	assert_true((await vip.claim()).ok)
	assert_false(vip.is_waiting())
	assert_eq(client.items_of("permit"), 2)


## The server could still have meant the day before, if its clock was a little behind.
func test_reads_once_more_a_minute_into_the_day() -> void:
	await client.sign_in()
	await vip.claim()
	clock.advance(SECONDS_TO_NEXT_DAY)
	line.sent.clear()
	_show_for(59)
	assert_eq(_reads(), 1)
	_show_for(SECONDS_PER_HOUR)
	assert_eq(_reads(), 2)


func test_a_new_day_opens_it_after_a_sleep() -> void:
	await client.sign_in()
	await vip.claim()
	let_phone_sleep(SECONDS_PER_DAY)
	_show_for(6)

	assert_true(vip.is_waiting())


func test_a_new_day_opens_it_once_the_connection_is_back() -> void:
	await client.sign_in()
	await vip.claim()
	line.is_cut = true
	clock.advance(SECONDS_TO_NEXT_DAY)
	_show_for(60)
	assert_false(vip.is_waiting())
	line.is_cut = false
	_show_for(16)

	assert_true(vip.is_waiting())


## Neither the day nor any other question about VIP sends something.
func test_only_the_question_whether_it_waits_reads_on_a_new_day() -> void:
	await client.sign_in()
	client.store.is_known()
	clock.advance(1)
	line.sent.clear()
	for hour: int in 48:
		clock.advance(SECONDS_PER_HOUR)
		assert_true(vip.is_known())
		assert_eq([vip.level(), vip.points(), vip.points_for(2), vip.last_level()], [1, 5, 8, 3])
		assert_eq(vip.daily_reward().items, {"permit": 1})
		client.store.offers()
		client.profile.missing_for_rename("Rex")
	assert_eq(_reads(), 0)

	vip.is_waiting()
	clock.advance(0)
	assert_eq(_reads(), 1)


func test_a_level_without_a_reward_reads_nothing_on_a_new_day() -> void:
	server.set_vip_level(2)
	await client.sign_in()
	line.sent.clear()
	clock.advance(SECONDS_PER_DAY)
	_show_for(60)

	assert_eq(_reads(), 0)


func test_a_refused_read_on_a_new_day_is_tried_later_and_later() -> void:
	await client.sign_in()
	await vip.claim()
	clock.advance(SECONDS_TO_NEXT_DAY)
	line.switch_to(ForgetfulServer.new(server))
	_show_for(0.5)
	line.sent.clear()
	_show_for(16)

	# After 1, 2, 4 and 8 seconds.
	assert_eq(_reads(), 4)
	assert_true(vip.is_known())


## The level of the read in the morning is the one that the next is compared with.
func test_a_new_day_neither_loses_nor_repeats_a_level() -> void:
	server.set_items("medal", 3)
	await client.sign_in()
	await vip.claim()
	clock.advance(SECONDS_TO_NEXT_DAY)
	_show_for(90)
	assert_eq(finished(), [])

	await client.use_item("medal")
	clock.advance(0)
	assert_eq(finished(), ["vip 2"])
	clock.advance(SECONDS_PER_DAY)
	_show_for(90)
	await client.use_item("medal")
	_show_for(90)
	assert_eq(finished(), ["vip 2", "vip 3"])


## Whichever of the two is first.
func test_a_level_is_told_when_the_order_and_the_new_day_meet() -> void:
	server.set_items("medal", 2)
	await client.sign_in()
	line.seconds_back = 1
	var both: Array[Callable] = [vip.is_waiting, _start.bind(client.use_item.bind("medal"))]
	for level: int in [2, 3]:
		clock.advance(SECONDS_PER_DAY)
		for step: Callable in both:
			step.call()
			clock.advance(0.5)
		clock.advance(5)
		assert_true(results[-1].ok)
		assert_eq([vip.level(), finished().slice(-1)], [level, ["vip %d" % level]])
		both.reverse()


## The player still saw what level 1 gives.
func test_the_server_gives_what_the_level_at_the_claim_gives() -> void:
	await client.sign_in()
	assert_eq(vip.daily_reward().resources, {"food": 600})
	server.set_vip_level(3)
	assert_true((await vip.claim()).ok)

	assert_eq([client.amount_of("gems"), client.items_of("permit")], [7, 0])
	assert_eq(vip.daily_reward().resources, {"gems": 2})


## Such as a button that claims everything.
func test_a_level_is_told_once_when_all_is_claimed_together() -> void:
	server.set_streak(1)
	line.seconds_back = 0.3
	_start(client.sign_in)
	clock.advance(5)
	_start(vip.claim)
	_start(client.daily_reward.claim)
	clock.advance(20)

	assert_true(results[1].ok and results[2].ok)
	assert_eq([vip.level(), finished()], [2, ["vip 2"]])


func test_another_level_opens_nothing_more_that_day() -> void:
	await client.sign_in()
	await vip.claim()
	_put_on_level(3)
	assert_eq(vip.daily_reward().resources, {"gems": 2})
	assert_false(vip.is_waiting())
	assert_eq((await vip.claim()).reason, "ALREADY_CLAIMED")


## Before the game has the update. The claim gives it all the same.
func test_does_not_know_a_reward_that_only_the_server_has() -> void:
	var of_server := [{"points": 0}, {"points": 5, "dailyReward": {"items": {"permit": 1}}}]
	var giving := {"points": 0, "dailyReward": {"items": {"permit": 9}}}
	for own: Array in [[giving], [giving, {"points": 5}]]:
		await _play_with(own, of_server)
		assert_eq([vip.level(), vip.daily_reward(), vip.is_waiting()], [1, null, false])
		assert_true((await vip.claim()).ok)
		assert_eq(client.items_of("permit"), 1)


## After an update of the game, before the one of the server.
func test_goes_by_the_game_for_a_reward_that_the_server_has_not() -> void:
	var giving := {"points": 5, "dailyReward": {"items": {"permit": 1}}}
	await _play_with([{"points": 0}, giving], [{"points": 0}, {"points": 5}])
	assert_true(vip.is_waiting())
	assert_eq((await vip.claim()).reason, "NO_VIP_DAILY_REWARD")
	assert_true(vip.is_waiting())
	assert_eq(client.items_of("permit"), 0)


func test_a_game_without_vip_has_none() -> void:
	await _play_with(null, null)
	assert_eq([vip.daily_reward(), vip.is_waiting()], [null, false])
	assert_eq((await vip.claim()).reason, "NO_VIP_DAILY_REWARD")
	clock.advance(SECONDS_PER_DAY)
	_show_for(5)
	assert_eq(_reads(), 0)


func test_the_report_has_what_came_in() -> void:
	server.set_amount("food", 900)
	await client.sign_in()
	client.reports.is_known()
	clock.advance(0)
	await vip.claim()
	client.reports.is_known()
	clock.advance(0)

	var report := client.reports.all()[0]
	assert_eq([report.kind, report.payload["level"]], [FourXReport.VIP_DAILY_REWARD, 1.0])
	assert_eq([report.reward.resources, report.reward.items], [{"food": 100}, {"permit": 1}])


## Puts the player there, and lets the client hear of it.
func _put_on_level(level: int) -> void:
	server.set_vip_level(level)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	vip.level()
	clock.advance(0)
	assert_eq(vip.level(), level)


## Signs in to level 1 on a server with a ladder of its own.
func _play_with(own: Variant, of_server: Variant) -> void:
	client.free()
	server = FourXFakeServer.new(_pack_with(of_server), clock)
	line.switch_to(server)
	sessions = SessionMemory.new()
	client = FourXClient.new(line, _pack_with(own), sessions, clock)
	add_child_autofree(client)
	vip = client.vip
	if of_server != null:
		server.set_vip_level(1)
	line.sent.clear()
	assert_true((await client.sign_in()).ok)


func _pack_with(ladder: Variant) -> PackInMemory:
	var kinds := {
		"resources": [],
		"buildings": [],
		"items": [{"id": "permit", "effect": {"type": "vipPoints", "amount": 1}}],
	}
	if ladder != null:
		kinds["vip"] = {"levels": ladder}
	return PackInMemory.new(kinds)


## Asks four times a second, like a screen that is shown.
func _show_for(seconds: float) -> void:
	vip.is_waiting()
	for quarter: int in int(seconds * 4):
		clock.advance(0.25)
		vip.is_waiting()


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _reads() -> int:
	return line.sent_to("/vip").size()
