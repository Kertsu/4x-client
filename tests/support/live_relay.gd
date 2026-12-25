extends "res://addons/4x_client/connection/live_line.gd"
## A line for live updates on its way through `line.gd`, for a test to listen in on and to disturb.

const Clock := preload("res://addons/4x_client/time/clock.gd")
const LiveLine := preload("res://addons/4x_client/connection/live_line.gd")

## The kinds of messages that got through, oldest first.
var heard: Array[String] = []
var is_over := false
## Gives another line behind this one, when the last one ended before anything came on it, as often
## as `tries_left` says.
var try_again: Callable
var tries_left := 0

## The line behind it, or null for one on which only the test says something.
var _source: LiveLine
var _is_cut: Callable
var _alarm: Clock.Alarm


## Passes on what comes on `source`, but not while `is_cut`. Then nobody hears that it is dead.
func follow(source: LiveLine, is_cut: Callable) -> void:
	_source = source
	_is_cut = is_cut
	source.told.connect(_pass_on)
	source.ended.connect(_pass_end_on)


## A message without anything but its kind.
func tell(kind: String) -> void:
	tell_message({"type": kind})


func tell_message(message: Dictionary) -> void:
	heard.append(str(message.get("type")))
	told.emit(message)


func end(code: int) -> void:
	is_over = true
	ended.emit(code)


func end_soon(code: int, clock: Clock) -> void:
	_alarm = clock.alarm_in(0.0)
	_alarm.rang.connect(end.bind(code))


func close() -> void:
	is_over = true
	_alarm = null
	if _source:
		_source.told.disconnect(_pass_on)
		_source.ended.disconnect(_pass_end_on)
		_source.close()
	_source = null


func _pass_on(message: Dictionary) -> void:
	if not _is_cut.call():
		tell_message(message)


func _pass_end_on(code: int) -> void:
	if heard.is_empty() and code == NO_CODE and tries_left > 0:
		tries_left -= 1
		var next: LiveLine = try_again.call()
		follow(next, _is_cut)
	elif not _is_cut.call():
		end(code)
