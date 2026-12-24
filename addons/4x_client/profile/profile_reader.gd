extends RefCounted
## What some players show of themselves, for a list of the server that has only their ids.
##
## Their profiles are read one at a time, in the order of the list, and seldom again. All of it is
## read only while somebody asks.

const Answer := preload("../connection/answer.gd")
const Clock := preload("../time/clock.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const ShownProfile := preload("shown_profile.gd")

const PATH := "/bases/%s/profile"

const MS_PER_SECOND := 1000.0
const NEVER_MS := -1

## Hardly anybody changes their name while they are on such a list.
const LIFE_MS := 300_000

## The engine lets a player read 20 times a second, and past that it makes everything wait, orders
## too. So a long list leaves most of that to the others.
const MS_BETWEEN_READS := 100

## How long one profile is tried, before it is the turn of the next.
const PATIENCE_SECONDS := 5.0

var _keeper: PartKeeper
var _clock: Clock

## Whom the last question was about, by base id.
var _asked_ids: Array[String] = []
## By base id, for everybody whose turn has come.
var _profiles: Dictionary[String, KeptAnswer] = {}
## When each of those was last read or tried, in ticks.
var _tried_ms: Dictionary[String, int] = {}

## The profile that was read last. Its read may still be under way.
var _last_read: KeptAnswer
## Whether the last question lacked a profile, or got one that may be old.
var _is_wanted := false
## The next one leaves at this moment or later, in ticks.
var _earliest_read_ms := 0
## For the next one.
var _alarm: Clock.Alarm


func _init(keeper: PartKeeper, clock: Clock) -> void:
	_keeper = keeper
	_clock = clock


## Reads what isn't known yet of these bases, or may be old.
func ask(asked_ids: Array[String]) -> void:
	_asked_ids = asked_ids
	_is_wanted = _find_due() != ""
	if _is_wanted and not _is_reading():
		_read_soon()


## Null while it isn't known.
func find(base_id: String) -> ShownProfile:
	return _profiles[base_id].find_state() if base_id in _profiles else null


## Whose profile is kept.
func base_ids() -> Array[String]:
	return _profiles.keys()


## Forgets everybody but these.
func keep_only(kept_ids: Array[String]) -> void:
	_asked_ids = _asked_ids.filter(func(base_id: String) -> bool: return base_id in kept_ids)
	for base_id: String in _profiles.keys():
		if base_id not in kept_ids:
			_let_go(base_id)


## Says that what is known of them may be old now. It is read again when somebody asks.
func outdate() -> void:
	for kept: KeptAnswer in _profiles.values():
		kept.outdate()


func forget() -> void:
	keep_only([])
	_last_read = null
	_is_wanted = false
	if _alarm:
		_alarm.cancel()
	_alarm = null


func _is_reading() -> bool:
	return _last_read != null and _last_read.reader.is_reading()


## Whose profile should be read next, by base id, or empty.
func _find_due() -> String:
	var next := ""
	for base_id: String in _asked_ids:
		if base_id in _profiles and not _profiles[base_id].is_due():
			continue
		if not next or _goes_before(base_id, next):
			next = base_id
	return next


## What was never read comes first, and then what was tried longest ago. So one that can't be read
## doesn't hold up the others.
func _goes_before(base_id: String, other_id: String) -> bool:
	return _tried_ms.get(base_id, NEVER_MS) < _tried_ms.get(other_id, NEVER_MS)


## Not right now: what a game shows must not change while it asks.
func _read_soon() -> void:
	if not _alarm:
		var wait_ms := maxi(0, _earliest_read_ms - _clock.ticks_ms())
		_alarm = _clock.alarm_in(wait_ms / MS_PER_SECOND)
		_alarm.rang.connect(_read_next)


func _read_next() -> void:
	_alarm = null
	var due := _find_due()
	if not due or _is_reading():
		return

	if due not in _profiles:
		_add(due)
	_last_read = _profiles[due]
	_is_wanted = false
	_tried_ms[due] = _clock.ticks_ms()
	_earliest_read_ms = _clock.ticks_ms() + MS_BETWEEN_READS
	_last_read.read_again()


func _add(base_id: String) -> void:
	var kept := _keeper.keep(PATH % base_id, _to_profile)
	kept.follows_orders = false
	kept.follows_pack = false
	kept.reader.patience_seconds = PATIENCE_SECONDS
	kept.reader.answered.connect(_on_answered)
	_profiles[base_id] = kept


func _to_profile(answer: JsonRecord, at_ms: int) -> ShownProfile:
	var profile := ShownProfile.of(answer, at_ms)
	profile.old_from_ms = at_ms + LIFE_MS
	return profile


## A game that draws only when something has changed asks for the next one while this one is told.
func _on_answered(_answer: Answer) -> void:
	if _is_wanted:
		_read_soon()


func _let_go(base_id: String) -> void:
	_keeper.let_go(_profiles[base_id])
	_profiles.erase(base_id)
	_tried_ms.erase(base_id)
