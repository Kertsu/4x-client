extends RefCounted
## One answer of the server that a part knows, and that is kept true for as long as somebody asks.
##
## It is read when somebody asks and it may be old: when nothing is known yet, from the moment that
## the state names itself, after the phone slept, and after `outdate`. A question can name an
## earlier moment, see `ask_until`.

## A newer state came in. It comes before `changed`, for a part that has to work it in first.
signal taken(state: PartState)
## There is a newer state.
signal changed

const Answer := preload("../connection/answer.gd")
const Backoff := preload("../time/backoff.gd")
const BaseKeeper := preload("../base/base_keeper.gd")
const Clock := preload("../time/clock.gd")
const Courier := preload("../connection/courier.gd")
const JsonRecord := preload("../shared/json_record.gd")
const PartState := preload("part_state.gd")
const Reader := preload("../connection/reader.gd")
const Stopwatch := preload("../time/stopwatch.gd")

const MS_PER_SECOND := 1000.0
const UNTOUCHED_MS := -1

## Reads that the server refuses get further apart, up to this.
const LONGEST_RETRY_DELAY_SECONDS := 60.0

## Null until the first sign-in.
var reader: Reader

## Whether orders change it. Then it is read again before one of them gives its result.
var follows_orders := true

## Whether the server's pack has a say in it, such as in a price or a reward. Then nothing is known
## of it any more once there is another pack, or a part would mix the two. Without this it is only
## old.
var follows_pack := true

## For an answer that the server can refuse for good. It makes a state of a refusal that says how it
## is, and null of one after which it is read again, like after every refusal without this:
## `func(code: String, at_ms: int) -> PartState`.
var to_refused_state: Callable

var _courier: Courier
var _clock: Clock
var _path: String
var _to_state: Callable

## Null until signed in.
var _base: BaseKeeper
## Null until the server has answered.
var _state: PartState

var _is_outdated := false
## When something last happened that can have changed it, in ticks, or `UNTOUCHED_MS` when the state
## has all of that.
var _touched_ms := UNTOUCHED_MS
## Runs since something last asked for a read, to notice a sleep.
var _awake: Stopwatch
## For the read that somebody has just asked for.
var _alarm: Clock.Alarm

var _backoff := Backoff.new(LONGEST_RETRY_DELAY_SECONDS)
## After a refused read, the next one leaves at this moment or later, in ticks.
var _earliest_read_ms := 0


## `path` is under the base, or a whole address when it starts with a `/`. `to_state` makes a state
## of an answer:
## `func(answer: JsonRecord, at_ms: int) -> PartState`. The answer is from `at_ms` on the server's
## clock, or from a little later.
func _init(courier: Courier, clock: Clock, path: String, to_state: Callable) -> void:
	_courier = courier
	_clock = clock
	_path = path
	_to_state = to_state


## Begins with the player whose base `base` keeps.
func start(base: BaseKeeper) -> void:
	_base = base
	_awake = Stopwatch.new(_clock)
	reader = Reader.new(_courier, _clock)
	reader.path = _path if _path.begins_with("/") else "/bases/%s/%s" % [base.state.id, _path]
	reader.answered.connect(_take)


## Forgets everything about the player. The reader stays until the next start, because a read may
## still be on its way.
func stop() -> void:
	if not _base:
		return

	reader.stop()
	if _alarm:
		_alarm.cancel()
	_alarm = null
	_base = null
	_state = null
	_is_outdated = false
	_touched_ms = UNTOUCHED_MS
	_wait_no_more()


## What is known now, or null. When that may be old, it is read again.
func ask() -> PartState:
	if is_due() and not _alarm:
		# Not right now: a server inside the game answers at once, and then a question would change
		# what the game is just showing.
		_alarm = _clock.alarm_in(0.0)
		_alarm.rang.connect(_on_alarm)

	return _state


## The same, for a question about something that gets old sooner than the rest of the state: at
## `old_from_ms`. When nobody asks this, that moment makes nothing read again.
func ask_until(old_from_ms: int) -> PartState:
	if _base and _base.now_ms() >= old_from_ms:
		# Not by `outdate()`, which would also end the wait after a refused read.
		_is_outdated = true
	return ask()


## What is known now, or null. This reads nothing, for a part that decides itself what to read next.
func find_state() -> PartState:
	return _state


## Whether it may be old, and nothing keeps it from being read now.
func is_due() -> bool:
	return _needs_read() and _clock.ticks_ms() >= _earliest_read_ms


## Whether something happened that can have changed it and that the state may not have yet. Its age
## alone is no such thing. While `taken` comes, this is still about the state before.
func is_outdated() -> bool:
	return _touched_ms != UNTOUCHED_MS


## Says that it may be old now. It is read when somebody asks.
func outdate() -> void:
	_is_outdated = true
	_touched_ms = _clock.ticks_ms()
	_wait_no_more()
	if _base and reader.is_reading():
		read_again()


## Goes on with another pack.
func change_pack() -> void:
	if follows_pack:
		_state = null
	outdate()


## Reads it, whether or not somebody asks.
func read_again() -> void:
	_is_outdated = false
	_awake = Stopwatch.new(_clock)
	reader.read_again()


func _needs_read() -> bool:
	if not _base or reader.is_reading():
		return false

	return not _state or _is_outdated or _base.now_ms() >= _state.old_from_ms or _awake.has_jumped()


func _on_alarm() -> void:
	_alarm = null
	if _needs_read():
		read_again()


func _take(answer: Answer) -> void:
	if not answer.is_final():
		# That is no refusal, so there is no wait before the next read. Trying is up to the courier.
		_is_outdated = true
		return

	var problems: Array[String] = []
	var newer: PartState
	var at_ms := _base.now_ms() - (_clock.ticks_ms() - answer.sent_ticks_ms)
	if answer.is_ok():
		newer = _to_state.call(JsonRecord.of(answer.body, "", problems), at_ms)
	elif to_refused_state.is_valid():
		newer = to_refused_state.call(answer.code(), at_ms)
	if not problems.is_empty():
		push_error("4x-client can't read %s: %s" % [_path, problems[0]])
	if not newer or not problems.is_empty():
		_is_outdated = true
		_earliest_read_ms = _clock.ticks_ms() + int(_backoff.next_seconds() * MS_PER_SECOND)
		return

	_state = newer
	_is_outdated = false
	_wait_no_more()
	taken.emit(newer)
	if answer.sent_ticks_ms >= _touched_ms:
		_touched_ms = UNTOUCHED_MS
	changed.emit()


func _wait_no_more() -> void:
	_earliest_read_ms = 0
	_backoff.reset()
