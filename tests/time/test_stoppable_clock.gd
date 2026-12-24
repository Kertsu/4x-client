extends GutTest

const HandClock := preload("res://tests/support/hand_clock.gd")
const StoppableClock := preload("res://addons/4x_client/time/stoppable_clock.gd")

var source: HandClock
var clock: StoppableClock
var rung: Array[String]


func before_each() -> void:
	source = HandClock.new()
	clock = StoppableClock.new(source)
	rung = []


func test_is_the_other_clock_until_it_is_stopped() -> void:
	var alarm := clock.alarm_in(2)
	alarm.rang.connect(rung.append.bind("two"))
	source.advance(1)
	assert_eq(rung, [])
	source.advance(1)
	assert_eq(rung, ["two"])
	assert_eq([clock.ticks_ms(), clock.wall_ms()], [source.ticks_ms(), source.wall_ms()])


func test_no_alarm_rings_once_it_is_stopped() -> void:
	var before := clock.alarm_in(1)
	before.rang.connect(rung.append.bind("before"))
	clock.stop()
	var after := clock.alarm_in(1)
	after.rang.connect(rung.append.bind("after"))
	source.advance(60)

	assert_eq(rung, [])
	assert_eq(source.alarms_set, 1)


## It would hold them for as long as the player plays.
func test_does_not_hold_an_alarm_that_nobody_wants() -> void:
	var alarm := clock.alarm_in(1)
	var held: WeakRef = weakref(alarm)
	alarm = null

	assert_true(held.get_ref() == null)
	assert_eq(clock.get_signal_connection_list("_stopped"), [])
