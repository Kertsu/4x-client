extends "clock.gd"
## Another clock, until it is stopped. From then on no alarm of it rings, also none that was set
## before, so whoever waits for one doesn't go on.
##
## A client gives it to everything that needs the time. So nothing goes on once the client is
## gone, and nothing that sets an alarm has to see to that itself.

## The alarms listen to it, because it doesn't hold them: whoever wants one does.
signal _stopped

const Clock := preload("clock.gd")

var _clock: Clock
var _is_stopped := false


func _init(clock: Clock) -> void:
	_clock = clock


func ticks_ms() -> int:
	return _clock.ticks_ms()


func wall_ms() -> int:
	return _clock.wall_ms()


func alarm_in(seconds: float) -> Alarm:
	if _is_stopped:
		return Alarm.new()

	var alarm := _clock.alarm_in(seconds)
	_stopped.connect(alarm.cancel)
	return alarm


func stop() -> void:
	_is_stopped = true
	_stopped.emit()
