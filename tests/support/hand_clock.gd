extends "res://addons/4x_client/time/clock.gd"
## A clock that a test moves by hand. Alarms ring on the way, at their own time.

const MS_PER_SECOND := 1000

## How many alarms were ever asked for.
var alarms_set := 0
## How much too early the alarms ring that are set for a second or more. Those of the real clock can
## be a frame early.
var early_ms := 0

## Any numbers will do, as long as nothing relies on them being small or related.
var _ticks_ms := 77_000
var _wall_ms := 1_767_225_600_000
## Only weak references, like the real clock: whoever wants an alarm has to hold on to it.
var _alarms: Array[PendingAlarm] = []


class PendingAlarm:
	extends RefCounted
	var at_ms: int
	var alarm: WeakRef


func ticks_ms() -> int:
	return _ticks_ms


func wall_ms() -> int:
	return _wall_ms


func alarm_in(seconds: float) -> Alarm:
	alarms_set += 1
	var alarm := Alarm.new()
	var pending := PendingAlarm.new()
	pending.at_ms = _ticks_ms + ceili(seconds * MS_PER_SECOND)
	if seconds >= 1.0:
		pending.at_ms -= early_ms
	pending.alarm = weakref(alarm)
	_alarms.append(pending)
	return alarm


func advance(seconds: float) -> void:
	var end_ms := _ticks_ms + roundi(seconds * MS_PER_SECOND)
	while ring_next_alarm(end_ms):
		pass
	_move(end_ms - _ticks_ms)


## Goes to the next alarm up to `end_ms`, in ticks, and rings it. False when there is none.
func ring_next_alarm(end_ms: int) -> bool:
	var next: PendingAlarm = null
	for pending: PendingAlarm in _alarms:
		if pending.at_ms <= end_ms and (not next or pending.at_ms < next.at_ms):
			next = pending
	if not next:
		return false

	_alarms.erase(next)
	_move(maxi(0, next.at_ms - _ticks_ms))
	var alarm: Alarm = next.alarm.get_ref()
	if alarm:
		alarm.ring()
	return true


## The phone sleeps: its timers and ticks stand still, and only its clock goes on.
func sleep(seconds: float) -> void:
	_wall_ms += roundi(seconds * MS_PER_SECOND)


## The player sets the phone's clock to another time.
func change_wall_clock(seconds: float) -> void:
	_wall_ms += roundi(seconds * MS_PER_SECOND)


func _move(milliseconds: int) -> void:
	_ticks_ms += milliseconds
	_wall_ms += milliseconds
