extends GutTest

const HandClock := preload("res://tests/support/hand_clock.gd")
const ServerClock := preload("res://addons/4x_client/time/server_clock.gd")

## Some moment on the server. It has nothing to do with the phone's clock.
const SERVER_MS := 1_900_000_000_000

var clock: HandClock
var server_clock: ServerClock


func before_each() -> void:
	clock = HandClock.new()
	server_clock = ServerClock.new(clock)


func test_goes_on_from_what_the_answer_says() -> void:
	_hear(SERVER_MS, 0)
	assert_eq(server_clock.now_ms(), SERVER_MS)

	clock.advance(90)
	assert_eq(server_clock.now_ms(), SERVER_MS + 90_000)


func test_does_not_care_what_the_phone_clock_says() -> void:
	clock.change_wall_clock(-86_400 * 400)
	_hear(SERVER_MS, 0)
	clock.change_wall_clock(7200)

	assert_eq(server_clock.now_ms(), SERVER_MS)


func test_is_never_ahead_of_the_server() -> void:
	# The answer was 300 ms on its way back, so it is 300 ms later on the server by now.
	_hear(SERVER_MS, 300)

	assert_between(server_clock.now_ms(), SERVER_MS, SERVER_MS + 300)


func test_a_faster_answer_makes_it_more_exact() -> void:
	_hear(SERVER_MS, 300)
	assert_eq(_behind(SERVER_MS + 300), 300)

	clock.advance(10)
	_hear(SERVER_MS + 10_300, 20)
	assert_eq(_behind(SERVER_MS + 10_320), 20)


func test_a_slower_answer_does_not_make_it_worse() -> void:
	_hear(SERVER_MS, 20)
	clock.advance(10)
	_hear(SERVER_MS + 10_020, 4000)

	assert_eq(_behind(SERVER_MS + 14_020), 20)


func test_finds_the_time_again_after_the_phone_slept() -> void:
	_hear(SERVER_MS, 0)
	clock.sleep(3600)
	assert_eq(server_clock.now_ms(), SERVER_MS)

	_hear(SERVER_MS + 3_600_000, 0)
	assert_eq(server_clock.now_ms(), SERVER_MS + 3_600_000)


func test_goes_back_when_it_was_ahead() -> void:
	_hear(SERVER_MS, 0)
	# The phone's ticks went 3 seconds too fast, or the server's own clock was set right.
	clock.advance(103)
	_hear(SERVER_MS + 100_000, 0)

	assert_eq(server_clock.now_ms(), SERVER_MS + 100_000)


## An answer that says `server_ms` and then takes `back_ms` to come back.
func _hear(server_ms: int, back_ms: int) -> void:
	var sent_ms := clock.ticks_ms()
	clock.advance(back_ms / 1000.0)
	server_clock.learn(server_ms, sent_ms, clock.ticks_ms())


func _behind(true_ms: int) -> int:
	return true_ms - server_clock.now_ms()
