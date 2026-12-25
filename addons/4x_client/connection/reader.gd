extends RefCounted
## Keeps one answer of the server true. It reads the answer again when something may have changed
## it, and only trusts a read that left after that.
##
## However often it is asked to, one read is under way. Without a connection that one waits for it.

## The answer to a read came in, also when it is a refusal, or the read ended undecided.
signal answered(answer: Answer)

const Answer := preload("answer.gd")
const Clock := preload("../time/clock.gd")
const Courier := preload("courier.gd")
const Request := preload("request.gd")

## What to read.
var path: String
## How long a read is tried before it ends undecided, for whoever would rather read something else
## then.
var patience_seconds := INF
## Whether an order waits for this. Then its read goes before those that nobody waits for.
var is_awaited := false:
	set(value):
		is_awaited = value
		if _request:
			_request.is_awaited = value

## The path that the last answer is about, for whoever changes `path` between two reads. A read that
## waited can have left with the one before.
var answered_path := ""

## Whether the next read has to know what was there before the next order. Then it is false again.
var goes_first := false

var _courier: Courier
var _clock: Clock
var _is_stopped := false

## The read that is under way, or null.
var _request: Request
## When something last asked for a read, in ticks. Only a read that left after it can know about it.
var _outdated_ticks_ms := 0
## Whether that was while the last answer was being told, so that the answer can't know about it.
var _is_asked_again := false
## Rings for everybody who waits for the read.
var _waiting: Array[Clock.Alarm] = []


func _init(courier: Courier, clock: Clock) -> void:
	_courier = courier
	_clock = clock


func is_reading() -> bool:
	return _request != null


func read_again() -> void:
	_outdated_ticks_ms = _clock.ticks_ms()
	_is_asked_again = true
	if is_reading():
		_courier.hurry(_request)
	else:
		@warning_ignore("missing_await")
		_read_until_current()


## Waits for the read that is under way, but no longer than `seconds`.
func wait_until_read(seconds: float) -> void:
	if not is_reading():
		return

	var over := _clock.alarm_in(seconds)
	_waiting.append(over)
	await over.rang
	_waiting.erase(over)


## Nothing is told after this. A read that is under way ends when the courier drops it.
func stop() -> void:
	_is_stopped = true


func _read_until_current() -> void:
	var is_current := false
	while not is_current and not _is_stopped:
		_request = Request.read(path)
		_request.is_awaited = is_awaited
		_request.goes_first = goes_first
		goes_first = false
		var answer := await _courier.deliver(_request, patience_seconds)
		is_current = answer.sent_ticks_ms >= _outdated_ticks_ms or not answer.is_final()
		_is_asked_again = false
		if not _is_stopped:
			answered_path = _request.path
			answered.emit(answer)
		is_current = is_current and not _is_asked_again

	_request = null
	is_awaited = false
	for over: Clock.Alarm in _waiting.duplicate():
		over.ring()
