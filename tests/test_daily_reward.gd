extends "support/client_test.gd"
## The daily reward, as the first part beside the base: asking, claiming and listening.

const ForgetfulServer := preload("res://tests/support/forgetful_server.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const SECONDS_PER_HOUR := 3600
const SECONDS_PER_DAY := 24 * SECONDS_PER_HOUR

## The tests start at midnight, and the pack's day at 4.
const SECONDS_TO_NEXT_DAY := 4 * SECONDS_PER_HOUR

var part: FourXDailyReward
var claims: Array[FourXClaim]


func before_each() -> void:
	super()
	claims = []
	part = client.daily_reward
	part.changed.connect(_note.bind("reward"))
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_knows_nothing_until_the_server_has_answered() -> void:
	assert_false(part.is_known())
	assert_false(part.is_waiting())
	assert_eq(part.streak(), 0)
	assert_eq(part.next_reward().resources, {})
	assert_eq(news, [])

	clock.advance(0)
	assert_eq(news, ["reward"])
	assert_true(part.is_known())
	assert_true(part.is_waiting())
	assert_eq(part.next_reward().resources, {"food": 50})


func test_sends_nothing_while_nobody_asks() -> void:
	clock.advance(SECONDS_PER_DAY)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(60)

	assert_eq(_reads(), 0)


func test_reads_once_however_often_it_is_asked() -> void:
	server.answer_delay_seconds = 2
	_show_for(10)

	assert_eq(_reads(), 1)
	assert_eq(news.count("reward"), 1)


func test_reads_wait_for_the_connection_without_piling_up() -> void:
	line.is_cut = true
	_show_for(120)
	line.is_cut = false
	line.sent.clear()
	_show_for(20)

	assert_true(part.is_known())
	assert_eq(_reads(), 1)


func test_a_refused_read_is_tried_again_later_and_later() -> void:
	line.switch_to(ForgetfulServer.new(server))
	_show_for(0.5)
	line.sent.clear()
	_show_for(16)

	# After 1, 2, 4 and 8 seconds.
	assert_eq(_reads(), 4)
	assert_false(part.is_known())


func test_claims_the_reward() -> void:
	server.set_streak(1)
	var claim := await part.claim()

	assert_true(claim.ok)
	assert_eq(claim.reason, "")
	assert_eq(claim.reward.resources, {"wood": 200, "gems": 1})
	assert_eq(claim.reward.items, {"permit": 2})
	assert_eq(client.items_of("permit"), 2)


func test_everything_is_up_to_date_when_the_claim_gives_its_result() -> void:
	line.seconds_back = 1
	_claim()
	clock.advance(2.9)
	assert_eq(claims, [])

	clock.advance(0.1)
	assert_true(claims[0].ok)
	assert_true(part.is_known())
	assert_false(part.is_waiting())
	assert_eq(part.streak(), 1)
	assert_eq(part.next_reward().items, {"permit": 2})
	assert_eq(client.amount_of("food"), 153)
	# Nobody waits for the VIP level, so it is read after that.
	assert_eq([line.sent.size(), line.sent_to("/vip")], [4, line.sent.slice(3)])


func test_says_what_a_full_store_really_took() -> void:
	server.set_amount("food", 980)
	var claim := await part.claim()

	assert_eq(claim.reward.resources, {"food": 20})
	assert_eq(client.amount_of("food"), 1000)


func test_a_second_claim_on_the_same_day_is_refused() -> void:
	server.answer_delay_seconds = 1
	_claim()
	_claim()
	clock.advance(20)

	assert_true(claims[0].ok)
	assert_eq(claims[1].reason, "ALREADY_SIGNED_IN")
	assert_eq(claims[1].reward.resources, {})
	assert_eq(part.streak(), 1)


func test_a_refused_claim_is_up_to_date_too() -> void:
	part.is_waiting()
	clock.advance(0)
	await make_claim_on_the_server()
	assert_true(part.is_waiting())

	var claim := await part.claim()
	assert_eq(claim.reason, "ALREADY_SIGNED_IN")
	assert_false(part.is_waiting())


func test_a_claim_whose_answer_got_lost_still_says_what_the_player_got() -> void:
	line.lost_answers = 1
	_claim()
	assert_eq(claims, [])
	clock.advance(1)

	assert_true(claims[0].ok)
	assert_eq(claims[0].reward.resources, {"food": 50})
	assert_eq(part.streak(), 1)
	assert_eq(client.amount_of("food"), 151)


func test_a_claim_without_a_connection_ends_and_shows_up_later() -> void:
	line.lost_answers = 1
	_claim()
	line.is_cut = true
	clock.advance(31)
	assert_eq(claims[0].reason, FourXResult.NO_ANSWER)

	line.is_cut = false
	clock.advance(15)
	assert_true(part.is_known())
	assert_false(part.is_waiting())


## It ran, and only what comes after it is missing.
func test_a_claim_gives_its_result_when_the_connection_fails_after_it() -> void:
	line.seconds_back = 1
	_claim()
	clock.advance(0.5)
	line.is_cut = true
	clock.advance(30)
	assert_eq(claims, [])

	clock.advance(1)
	assert_true(claims[0].ok)
	assert_eq(claims[0].reward.resources, {"food": 50})


func test_can_not_claim_without_signing_in() -> void:
	client.sign_out()
	line.sent.clear()
	var claim := await part.claim()

	assert_eq(claim.reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(line.sent.size(), 0)


func test_a_new_day_starts_while_the_game_is_open() -> void:
	await part.claim()
	clock.advance(SECONDS_TO_NEXT_DAY - 1)
	news.clear()
	_show_for(0.75)
	assert_false(part.is_waiting())
	assert_eq(news.count("reward"), 0)

	_show_for(1)
	assert_true(part.is_waiting())
	assert_eq(news.count("reward"), 1)
	assert_eq(part.streak(), 1)

	# Once more, because in the first minute the server's clock can be a little behind.
	_show_for(120)
	assert_eq(news.count("reward"), 2)


## The base isn't read for hours, and the client is ahead when the day starts.
func test_a_server_that_is_a_little_behind_hides_no_reward() -> void:
	await part.claim()
	server.fill_storage()
	clock.advance(SECONDS_PER_HOUR)
	server._ahead_of_ticks_ms -= 1000
	clock.advance(SECONDS_TO_NEXT_DAY - SECONDS_PER_HOUR)
	_show_for(90)

	assert_true(part.is_waiting())


func test_a_new_day_starts_while_the_phone_sleeps() -> void:
	await part.claim()
	let_phone_sleep(SECONDS_PER_DAY)
	assert_false(part.is_waiting())

	clock.advance(0)
	assert_true(part.is_waiting())


## Like a new day that starts while another app is in front.
func test_reads_again_after_the_app_was_away() -> void:
	_show_for(1)
	await make_claim_on_the_server()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(_reads(), 1)
	_show_for(1)

	assert_eq(_reads(), 2)
	assert_false(part.is_waiting())


func test_the_clock_of_the_phone_does_not_start_a_day() -> void:
	await part.claim()
	clock.change_wall_clock(3 * SECONDS_PER_DAY)
	_show_for(10)
	assert_false(part.is_waiting())

	clock.change_wall_clock(-9 * SECONDS_PER_DAY)
	_show_for(10)
	assert_false(part.is_waiting())
	assert_eq(part.streak(), 1)


func test_reads_again_when_the_server_rings() -> void:
	line.has_doorbell = true
	_show_for(1)
	server.set_streak(2)
	assert_eq(part.streak(), 0)
	clock.advance(0)

	assert_eq(part.streak(), 2)


## The read that is under way left before the ring, so its answer may lack what is new.
func test_reads_once_more_when_the_server_rings_during_a_read() -> void:
	line.has_doorbell = true
	line.seconds_back = 1
	_show_for(0.5)
	server.set_streak(2)
	clock.advance(5)

	assert_eq(part.streak(), 2)
	assert_eq(_reads(), 2)


func test_keeps_what_it_knows_without_a_connection() -> void:
	await part.claim()
	line.is_cut = true
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_show_for(SECONDS_PER_HOUR)

	assert_true(part.is_known())
	assert_eq(part.streak(), 1)


func test_starts_with_nothing_for_the_next_player() -> void:
	await part.claim()
	client.sign_out()
	assert_false(part.is_known())
	assert_eq(part.streak(), 0)
	assert_eq(part.next_reward().items, {})

	await client.sign_in()
	assert_false(part.is_known())
	assert_eq(part.streak(), 0)
	news.clear()
	clock.advance(0)
	assert_eq(news, ["reward"])
	assert_true(part.is_waiting())


func test_an_answer_for_the_player_before_shows_nothing() -> void:
	await part.claim()
	line.seconds_back = 5
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	part.is_known()
	clock.advance(6)
	client.sign_out()
	line.seconds_back = 0
	news.clear()
	_start(client.sign_in)
	clock.advance(60)

	assert_true(client.is_signed_in())
	assert_eq(news.count("reward"), 0)
	assert_eq(part.streak(), 0)


func test_a_question_before_signing_out_reads_nothing_for_the_next_player() -> void:
	part.is_known()
	client.sign_out()
	await client.sign_in()
	clock.advance(1)
	assert_eq(_reads(), 0)

	part.is_known()
	clock.advance(0)
	assert_true(part.is_known())


## The read that was dropped says nothing about the next player.
func test_reads_at_once_for_the_next_player() -> void:
	server.answer_delay_seconds = 1
	_show_for(0.5)
	client.sign_out()
	server.answer_delay_seconds = 0
	_start(client.sign_in)
	clock.advance(0.5)
	assert_true(client.is_signed_in())
	_show_for(0.25)

	assert_true(part.is_known())


func test_a_claim_ends_when_the_player_signs_out() -> void:
	server.answer_delay_seconds = 1
	_claim()
	client.sign_out()
	assert_eq(claims[0].reason, FourXResult.NO_ANSWER)

	clock.advance(60)
	assert_eq(claims.size(), 1)
	assert_false(part.is_known())


## What was decided stays true.
func test_a_claim_that_ran_says_so_when_the_player_signs_out() -> void:
	server.answer_delay_seconds = 1
	_claim()
	clock.advance(1.5)
	client.sign_out()

	assert_true(claims[0].ok)
	assert_false(part.is_known())
	assert_eq(news.count("reward"), 0)

	clock.advance(60)
	assert_eq(line.sent.size(), 2)


## A server inside the game answers at once, so all of it happens while something is being told.
func test_a_claim_from_a_handler_is_up_to_date_too() -> void:
	part.changed.connect(_claim, CONNECT_ONE_SHOT)
	_show_for(1)

	assert_true(claims[0].ok)
	assert_false(part.is_waiting())
	assert_eq(part.streak(), 1)


func test_a_claim_while_the_base_is_told_is_up_to_date_too() -> void:
	client.base_changed.connect(_claim, CONNECT_ONE_SHOT)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(0)

	assert_true(claims[0].ok)
	assert_eq(client.amount_of("food"), 150)
	assert_eq(part.streak(), 1)


func test_reads_once_more_when_the_server_rings_while_it_tells_something() -> void:
	line.has_doorbell = true
	part.changed.connect(server.set_streak.bind(3), CONNECT_ONE_SHOT)
	_show_for(1)

	assert_eq(part.streak(), 3)


func test_a_part_that_is_still_held_does_not_go_on_without_the_client() -> void:
	_show_for(1)
	client.free()
	line.sent.clear()
	_show_for(SECONDS_PER_HOUR)

	assert_false(part.is_known())
	assert_eq(line.sent.size(), 0)


func test_the_client_can_be_freed_with_the_claim_in_hand() -> void:
	server.answer_delay_seconds = 1
	@warning_ignore("missing_await")
	_claim_and_leave()
	clock.advance(60)

	assert_true(claims[0].ok)
	assert_false(is_instance_valid(client))


func test_an_order_does_not_wait_for_a_read_in_the_background() -> void:
	server.answer_delay_seconds = 1
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	part.is_known()
	clock.advance(0)
	var order := client.upgrade.bind("barracks")
	@warning_ignore("missing_await")
	order.call()
	clock.advance(3)

	var paths := line.sent.map(
		func(request: FourXConnection.Request) -> String: return request.path.get_file()
	)
	assert_eq(paths.slice(1), ["builds", "sign-in"])


func test_a_pack_without_daily_rewards_has_none() -> void:
	var kinds := {
		"resources": [{"id": "food", "defaultStorage": 100}],
		"buildings": [{"id": "hall", "levels": [{"buildSeconds": 1}]}],
	}
	line.switch_to(FourXFakeServer.new(PackInMemory.new(kinds), clock))
	client.sign_out()
	await client.sign_in()
	_show_for(1)

	assert_true(part.is_known())
	assert_false(part.is_waiting())
	assert_eq(part.next_reward().resources, {})
	assert_eq((await part.claim()).reason, "SIGN_IN_DISABLED")


## The same player claims, without this client hearing of it.
func make_claim_on_the_server() -> void:
	var request: FourXConnection.Request = line.sent[-1]
	var claim := line.RequestScript.action(request.path)
	claim.token = request.token
	assert_true((await server.send(claim)).is_ok())


func _start(call_it: Callable) -> void:
	@warning_ignore("missing_await")
	call_it.call()


## Asks four times a second, like a screen that is shown.
func _show_for(seconds: float) -> void:
	part.is_waiting()
	for quarter: int in int(seconds * 4):
		clock.advance(0.25)
		part.is_waiting()


func _claim() -> void:
	@warning_ignore("missing_await")
	_keep_claim()


func _keep_claim() -> void:
	claims.append(await part.claim())


func _claim_and_leave() -> void:
	claims.append(await part.claim())
	client.free()


## Reads of the daily reward.
func _reads() -> int:
	return (
		line
		. sent_to("/sign-in")
		. filter(func(request: FourXConnection.Request) -> bool: return not request.is_action())
		. size()
	)
