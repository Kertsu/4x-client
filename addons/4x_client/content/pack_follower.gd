extends RefCounted
## Notices that the server has another pack while the player is in, and brings it.
##
## The server names its pack with its answers, so nothing is asked only to find out. When the name
## is a new one, the pack is read in the background. It takes the place of the one in use together
## with the first base that a server with the new pack gives.
##
## While an engine is being replaced, servers with the old and the new pack answer in turn. An old
## one says `PACK_OUTDATED` as soon as it notices, within seconds. Until then the pack that the
## client had before the one in use counts as old.

## The pack is ready, or the base in hand is of another server. So the base should be read.
signal base_wanted

const Answer := preload("../connection/answer.gd")
const Backoff := preload("../time/backoff.gd")
const Clock := preload("../time/clock.gd")
const PackKeeper := preload("pack_keeper.gd")
const Stopwatch := preload("../time/stopwatch.gd")

const MS_PER_SECOND := 1000.0

## How long only servers with a pack from before have to answer, as if nothing was wrong, until it
## counts again. An outdated one notices sooner. For as long, one that said that it is outdated is
## taken at its word.
const RETURN_SECONDS := 20.0
## The same for a pack that only the first base came from. That server can also be the newer one. An
## engine looks every 5 seconds whether it is outdated.
const DOUBT_SECONDS := 6.0

## How often a pack that can't be got is tried: after this time first, then twice as long each time,
## up to the second one.
const FIRST_WAIT_SECONDS := 10.0
const LONGEST_WAIT_SECONDS := 600.0

## How often the base is read until a server with the new pack answers.
const MOST_BASE_READS := 10
const LONGEST_BASE_DELAY_SECONDS := 30.0

const NOT_MISSING := -1

var _keeper: PackKeeper
var _clock: Clock
var _is_live := false
## Counts up when something begins that makes a wait from before it pointless.
var _round := 0
var _is_fetching := false
var _is_asking_for_base := false
## The pack that waits for a base. Null without one.
var _next: PackKeeper.Candidate
var _alarm: Clock.Alarm
var _base_alarm: Clock.Alarm

var _last_named := ""
## Packs from before the one in use, and for how many seconds their servers aren't believed.
var _left: Dictionary[String, float] = {}
## Since when only servers with those answer, in ticks, or `NOT_MISSING`.
var _missing_since_ms := NOT_MISSING
## When a server with this pack last said that it is outdated, in ticks.
var _outdated_ms: Dictionary[String, int] = {}

## Packs that can't be used. The same name is the same pack, so that never gets better.
var _given_up: Array[String] = []
## Those that couldn't be got.
var _rests: Dictionary[String, Rest] = {}
var _waits: Dictionary[String, Backoff] = {}
## After any try that failed, no other pack is tried either for a while. While two servers answer in
## turn, both of their packs can fail.
var _last_rest: Rest


## Some time in which a pack isn't tried. A sleep counts.
class Rest:
	extends RefCounted
	var _seconds: float
	var _resting: Stopwatch

	func _init(seconds: float, clock: Clock) -> void:
		_seconds = seconds
		_resting = Stopwatch.new(clock)

	func is_over() -> bool:
		return _resting.seconds() >= _seconds


func _init(keeper: PackKeeper, clock: Clock) -> void:
	_keeper = keeper
	_clock = clock


## The player is in, with a base from a server that named `base_hash`. What signing in couldn't get
## is tried again after a while.
func start(base_hash: String) -> void:
	_is_live = _keeper.follows_server()
	if not _is_live:
		return

	_missing_since_ms = NOT_MISSING
	_left = {}
	# When the server didn't say so, the pack in use can be the old one.
	if _keeper.is_caught_up:
		if base_hash:
			_left[base_hash] = DOUBT_SECONDS
		if _keeper.hash_before:
			_left[_keeper.hash_before] = RETURN_SECONDS
	if base_hash and base_hash != _keeper.used_hash:
		want_base()
	if _keeper.failed and not _is_given_up(_keeper.failed):
		@warning_ignore("missing_await")
		_follow(_keeper.failed.pack_hash(), true)


## The player has left. What is under way ends without a word.
func stop() -> void:
	_is_live = false
	_begin_round()
	_is_fetching = false
	_next = null


## A server has named its pack. An outdated one has said so in the same answer.
func notice(pack_hash: String, is_outdated: bool) -> void:
	if not _is_live:
		return
	if is_outdated:
		_outdated_ms[pack_hash] = _clock.ticks_ms()
		return

	_last_named = pack_hash
	if pack_hash == _keeper.used_hash:
		_missing_since_ms = NOT_MISSING
	elif pack_hash in _left and _missing_since_ms == NOT_MISSING:
		_missing_since_ms = _clock.ticks_ms()
	var is_in_hand := _is_asking_for_base and pack_hash == _next.pack_hash()
	if not _is_fetching and not is_in_hand and _is_wanted(pack_hash):
		@warning_ignore("missing_await")
		_follow(pack_hash)


## Whether a server with this pack was replaced. An answer that names none is of no such server.
func is_replaced(pack_hash: String) -> bool:
	if not _is_live or pack_hash == _keeper.used_hash:
		return false
	if _is_outdated(pack_hash):
		return true
	if pack_hash not in _left or _is_outdated(_keeper.used_hash):
		return false

	return _missing_since_ms == NOT_MISSING or not _is_over(_missing_since_ms, _left[pack_hash])


## Lets the base be read a moment later, when whoever has an answer now is done with it.
func want_base() -> void:
	_base_alarm = _clock.alarm_in(0.0)
	_base_alarm.rang.connect(base_wanted.emit)


## Changes the pack when `answer`, which has a base, is the first from a server with the new one.
func change_with(answer: Answer) -> bool:
	if not _is_live or not _next or answer.pack_hash != _next.pack_hash():
		return false

	var newer := _next
	_next = null
	# While a still newer one is being read, that goes on.
	if not _is_fetching:
		_begin_round()
	if _keeper.used_hash:
		_left[_keeper.used_hash] = RETURN_SECONDS
	_missing_since_ms = NOT_MISSING
	_keeper.use(newer)
	return true


func _is_outdated(pack_hash: String) -> bool:
	return pack_hash in _outdated_ms and not _is_over(_outdated_ms[pack_hash], RETURN_SECONDS)


func _is_over(since_ms: int, seconds: float) -> bool:
	return _clock.ticks_ms() - since_ms >= seconds * MS_PER_SECOND


func _is_wanted(pack_hash: String) -> bool:
	var rest: Rest = _rests.get(pack_hash)
	return (
		pack_hash != _keeper.used_hash
		and pack_hash not in _given_up
		and not is_replaced(pack_hash)
		and (not rest or rest.is_over())
		and (not _last_rest or _last_rest.is_over())
	)


## Goes on until the pack is changed, or is found to be of no use, or something else begins. It
## waits at least until whoever asked has the answer that named the pack.
func _follow(pack_hash: String, is_put_off: bool = false) -> void:
	var current := _begin_round()
	_is_fetching = not is_put_off
	var goes_on: bool
	if is_put_off:
		goes_on = await _wait_long(pack_hash, current)
	else:
		goes_on = await _wait(0.0, current)
	# The answer that named the pack can have been the base that it was ready for.
	while goes_on and pack_hash != _keeper.used_hash:
		_is_fetching = true
		var candidate := await _get_ready(current)
		if current != _round:
			return
		_is_fetching = false
		if candidate.pack:
			_next = candidate
			await _change_soon(current)
			if current != _round:
				return
			_next = null
		elif _is_given_up(candidate):
			push_warning("4x-client can't use the server's new pack: %s" % candidate.result.message)
			return
		elif candidate.result.reason == Answer.CLIENT_UPDATE_REQUIRED:
			# Nothing is read any more, so no base would ever come with the new pack.
			return
		elif candidate.has_no_answer and not candidate.manifest and not _keeper.is_online():
			# That says nothing about the pack, and the next request waits for the connection. With a
			# manifest there is one, and it is the file that is too much for it.
			continue
		else:
			var why := "%s %s" % [candidate.result.reason, candidate.result.message]
			push_warning("4x-client couldn't get the server's new pack yet: %s" % why)
		# When the server is back at another pack by then, it takes an answer to go on.
		goes_on = await _wait_long(pack_hash, current) and _is_wanted(_last_named)
	if current == _round:
		_is_fetching = false


func _is_given_up(candidate: PackKeeper.Candidate) -> bool:
	if candidate.result.reason != FourXResult.PACK_UNREADABLE:
		return false

	_given_up.append(candidate.pack_hash())
	return true


func _get_ready(current: int) -> PackKeeper.Candidate:
	var candidate: PackKeeper.Candidate
	for attempt: int in PackKeeper.MOST_TRIES:
		if attempt > 0 and not await _wait(PackKeeper.RETRY_DELAY_SECONDS, current):
			break
		candidate = await _keeper.ask()
		if current != _round:
			break
		if candidate.result.ok:
			if _is_wanted(candidate.pack_hash()):
				await _keeper.fetch(candidate)
			else:
				candidate.fail(Answer.PACK_OUTDATED, "it is the one of another server")
		if candidate.pack or candidate.has_no_answer:
			break
		if candidate.result.reason not in PackKeeper.PASSING + [Answer.PACK_OUTDATED]:
			break
	return candidate


## Asks for the base until `change_with` has seen one from the new server.
func _change_soon(current: int) -> void:
	var backoff := Backoff.new(LONGEST_BASE_DELAY_SECONDS)
	var reads := 0
	_is_asking_for_base = true
	while reads < MOST_BASE_READS:
		base_wanted.emit()
		if current != _round or not await _wait(backoff.next_seconds(), current):
			return
		if _keeper.is_online():
			reads += 1
	_is_asking_for_base = false


## Gives the seconds until this pack is tried again.
func _put_off(pack_hash: String) -> float:
	if pack_hash not in _waits:
		_waits[pack_hash] = Backoff.new(LONGEST_WAIT_SECONDS / FIRST_WAIT_SECONDS)
	var seconds := _waits[pack_hash].next_seconds() * FIRST_WAIT_SECONDS
	_rests[pack_hash] = Rest.new(seconds, _clock)
	_last_rest = Rest.new(FIRST_WAIT_SECONDS, _clock)
	return seconds


## Waits until this pack may be tried again. An alarm can ring a moment before the time that it was
## set for, so the rest is over with it.
func _wait_long(pack_hash: String, current: int) -> bool:
	if not await _wait(_put_off(pack_hash), current):
		return false

	_rests.erase(pack_hash)
	_last_rest = null
	return true


## Gives false when something else has begun by then.
func _wait(seconds: float, current: int) -> bool:
	_alarm = _clock.alarm_in(seconds)
	await _alarm.rang
	return current == _round


func _begin_round() -> int:
	_round += 1
	_is_asking_for_base = false
	if _alarm:
		_alarm.cancel()
	_alarm = null
	return _round
