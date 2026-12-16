extends GutTest

const HandClock := preload("res://tests/support/hand_clock.gd")
const Stopwatch := preload("res://addons/4x_client/time/stopwatch.gd")

var clock: HandClock
var stopwatch: Stopwatch


func before_each() -> void:
	clock = HandClock.new()
	stopwatch = Stopwatch.new(clock)


func test_measures_from_when_it_was_made() -> void:
	clock.advance(12.5)
	assert_eq(stopwatch.seconds(), 12.5)
	assert_false(stopwatch.has_jumped())


func test_counts_a_sleep() -> void:
	clock.advance(1)
	clock.sleep(60)
	assert_eq(stopwatch.seconds(), 61.0)
	assert_true(stopwatch.has_jumped())


func test_does_not_run_backwards_when_the_phone_clock_is_set_back() -> void:
	clock.advance(5)
	clock.change_wall_clock(-3600)
	assert_eq(stopwatch.seconds(), 5.0)
	assert_true(stopwatch.has_jumped())
