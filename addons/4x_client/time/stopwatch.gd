extends RefCounted
## Measures from the moment it is made, and can tell whether the phone slept in between.

const Clock := preload("clock.gd")

const MS_PER_SECOND := 1000.0

## Both clocks of a phone run at slightly different speeds, and reading them takes a moment.
const MOST_SECONDS_APART := 2.0

var _clock: Clock
var _ticks_ms: int
var _wall_ms: int


func _init(clock: Clock) -> void:
	_clock = clock
	_ticks_ms = clock.ticks_ms()
	_wall_ms = clock.wall_ms()


## Seconds since it was made, with a sleep counted in. After the player moved the phone's clock
## forward it says too much, never too little.
func seconds() -> float:
	var ticks := _clock.ticks_ms() - _ticks_ms
	var wall := _clock.wall_ms() - _wall_ms
	return maxi(ticks, wall) / MS_PER_SECOND


## True when the phone slept since it was made, or when its clock was changed: from here the two
## look the same.
func has_jumped() -> bool:
	var ticks := _clock.ticks_ms() - _ticks_ms
	var wall := _clock.wall_ms() - _wall_ms
	return absi(wall - ticks) / MS_PER_SECOND > MOST_SECONDS_APART
