extends RefCounted
## A request on its way, from the moment it is given to the courier until it is decided.

signal _decided

const Answer := preload("answer.gd")
const Backoff := preload("../time/backoff.gd")
const Clock := preload("../time/clock.gd")
const Parcel := preload("parcel.gd")
const Request := preload("request.gd")
const Stopwatch := preload("../time/stopwatch.gd")

const NEVER_FAILED := -1

## The longest wait between two tries.
const LONGEST_RETRY_DELAY_SECONDS := 15.0

const MS_PER_SECOND := 1000.0

var request: Request
## The last thing the server said, also when that decided nothing.
var answer := Answer.none()
## When it was last sent without being decided, in ticks.
var failed_ms := NEVER_FAILED
## How often it was sent back because of its token.
var refused_tokens := 0

var _clock: Clock
var _patience_seconds: float
var _waiting: Stopwatch
## For a read that the server fails to answer, while it may answer the others.
var _backoff := Backoff.new(LONGEST_RETRY_DELAY_SECONDS)
## Such a read isn't sent before this moment, in ticks.
var _earliest_ms := 0
## Whether something else was answered since this one failed.
var _is_overtaken := false
## Whether this one fails, and not everything.
var _is_broken := false
var _is_decided := false
var _is_awaited := false


func _init(sent_request: Request, patience_seconds: float, clock: Clock) -> void:
	request = sent_request
	_clock = clock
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


## Takes an answer that decides nothing. When the server failed on this one and doesn't say when to
## try again, it waits longer every time, because an answer to another one doesn't help it.
func fail(with: Answer) -> void:
	answer = with
	failed_ms = _clock.ticks_ms()
	if _is_overtaken:
		_is_broken = true
	_is_overtaken = false
	if with.status >= Answer.FIRST_SERVER_ERROR and with.retry_after_seconds == 0.0:
		_is_broken = true
		_earliest_ms = failed_ms + int(_backoff.next_seconds() * MS_PER_SECOND)


## Lets it be sent again now.
func hurry() -> void:
	_earliest_ms = 0


## How long it has to wait because the server failed on it. What a player waits for doesn't.
func wait_left_ms() -> int:
	if request.is_action() or request.is_awaited:
		return 0

	return maxi(0, _earliest_ms - _clock.ticks_ms())


## Something else was answered.
func note_other_answer() -> void:
	_is_overtaken = failed_ms != NEVER_FAILED


## Whether it leaves before every order. That ends when it fails and other requests don't, so that
## orders don't wait for a broken read. While nothing gets through, or the server is busy, they
## couldn't leave either.
func goes_first() -> bool:
	return request.goes_first and not _is_broken


## Whether this read is more urgent than `other`, which has waited longer.
func goes_before(other: Parcel) -> bool:
	if request.is_awaited != other.request.is_awaited:
		return request.is_awaited

	return failed_ms < other.failed_ms


func patience_left_seconds() -> float:
	return _patience_seconds - _waiting.seconds()
