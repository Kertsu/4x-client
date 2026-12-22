extends RefCounted
## A request on its way, from the moment it is given to the courier until it is decided.

signal _decided

const Answer := preload("answer.gd")
const Clock := preload("../time/clock.gd")
const Parcel := preload("parcel.gd")
const Request := preload("request.gd")
const Stopwatch := preload("../time/stopwatch.gd")

const NEVER_FAILED := -1

var request: Request
## The last thing the server said, also when that decided nothing.
var answer := Answer.none()
## When it was last sent without being decided, in ticks.
var failed_ms := NEVER_FAILED
## How often it was sent back because of its token.
var refused_tokens := 0

var _patience_seconds: float
var _waiting: Stopwatch
var _is_decided := false
var _is_awaited := false


func _init(sent_request: Request, patience_seconds: float, clock: Clock) -> void:
	request = sent_request
	_patience_seconds = patience_seconds
	_waiting = Stopwatch.new(clock)


func decide() -> void:
	_is_decided = true
	_decided.emit()


func wait_until_decided() -> Answer:
	if not _is_decided:
		_is_awaited = true
		await _decided
	return answer


## Whether it was decided so fast that its sender doesn't know yet.
func is_ahead_of_its_sender() -> bool:
	return _is_decided and not _is_awaited


## Whether this read is more urgent than `other`, which has waited longer.
func goes_before(other: Parcel) -> bool:
	if request.is_awaited != other.request.is_awaited:
		return request.is_awaited

	return failed_ms < other.failed_ms


func patience_left_seconds() -> float:
	return _patience_seconds - _waiting.seconds()
