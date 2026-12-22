extends RefCounted
## Waits between tries: one second first, then twice as long each time, up to a limit.

const FIRST_SECONDS := 1.0
const GROWTH := 2.0

var _longest_seconds: float
var _next_seconds := FIRST_SECONDS


func _init(longest_seconds: float) -> void:
	_longest_seconds = longest_seconds


func next_seconds() -> float:
	var seconds := _next_seconds
	_next_seconds = minf(_next_seconds * GROWTH, _longest_seconds)
	return seconds


func reset() -> void:
	_next_seconds = FIRST_SECONDS
