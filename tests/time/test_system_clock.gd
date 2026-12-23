extends GutTest

const SystemClock := preload("res://addons/4x_client/time/system_clock.gd")

const LONGEST_WAIT_MS := 1000

var clock := SystemClock.new()


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0


## A sleep shows only when the two are apart.
func test_has_the_clock_of_the_phone_next_to_its_ticks() -> void:
	assert_almost_eq(clock.ticks_ms(), Time.get_ticks_msec(), 100)
	assert_almost_eq(clock.wall_ms() / 1000.0, Time.get_unix_time_from_system(), 1.0)


func test_an_alarm_rings_while_the_game_is_paused() -> void:
	get_tree().paused = true
	assert_true(await _rings_soon())


func test_an_alarm_keeps_its_pace_in_slow_motion() -> void:
	Engine.time_scale = 0.01
	assert_true(await _rings_soon())


## Counts frames by itself, because the waits of the test framework follow the game's time.
func _rings_soon() -> bool:
	# The frame before can have been a long one, which would count for the alarm.
	await get_tree().process_frame
	var rung: Array[bool] = []
	var alarm := clock.alarm_in(0.05)
	alarm.rang.connect(func() -> void: rung.append(true))
	var end_ms := Time.get_ticks_msec() + LONGEST_WAIT_MS
	while rung.is_empty() and Time.get_ticks_msec() < end_ms:
		await get_tree().process_frame

	return not rung.is_empty()
