extends RefCounted
## Who asks to join the player's alliance, and what each of them shows.
##
## The server's list has only ids, so everybody's profile is read too: one at a time, the oldest
## request first, and seldom again. All of it is read only while somebody asks for the list.

## The server says that the player is in no alliance.
signal found_nobody_in

const Answer := preload("../connection/answer.gd")
const Clock := preload("../time/clock.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const RequestList := preload("request_list.gd")
const ShownProfile := preload("../profile/shown_profile.gd")

const PATH := "alliance/requests"
const PROFILE_PATH := "/bases/%s/profile"

const MS_PER_SECOND := 1000.0
const NEVER_MS := -1

## Who asks is somebody new, and hardly ever changes their name while they wait.
const PROFILE_LIFE_MS := 300_000

## The engine lets a player read 20 times a second, and past that it makes everything wait, orders
## too. So a long list leaves most of that to the others.
const MS_BETWEEN_READS := 100

## How long one profile is tried, before it is the turn of the next.
const PATIENCE_SECONDS := 5.0

var _keeper: PartKeeper
var _clock: Clock

## Null until somebody asks for the list, so that a game without one reads nothing.
var _list: KeptAnswer
## By base id, for everybody on the list whose turn has come.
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
	keeper.stopped.connect(forget)


## Whether the server has told who asks. If not, or if that may be old, it is read.
func is_known() -> bool:
	if not _list:
		_list = _keeper.keep(PATH, RequestList.of)
		_list.taken.connect(_on_taken)
		_list.reader.answered.connect(_on_answered)
	return _list.ask() != null


## Everybody who asks, oldest first. Whose profile isn't known yet has no name. What may be old is
## read. Only for a player in an alliance: the server refuses it to the others.
func ask() -> Array[FourXJoinRequest]:
	is_known()
	_is_wanted = _find_due() != ""
	if _is_wanted and not _is_reading():
		_read_soon()
	var seen: Array[FourXJoinRequest] = []
	for request: FourXJoinRequest in _known():
		seen.append(request.seen_with(_find_profile(request.base_id)))
	return seen


## Forgets everything, because the player is in another alliance, in none, or gone.
func forget() -> void:
	if _list:
		_keeper.let_go(_list)
	_list = null
	for base_id: String in _profiles.keys():
		_let_go(base_id)
	_last_read = null
	_is_wanted = false
	if _alarm:
		_alarm.cancel()
	_alarm = null


func _known() -> Array[FourXJoinRequest]:
	var state: RequestList = _list.find_state() if _list else null
	return state.requests if state else ([] as Array[FourXJoinRequest])


## Null while it isn't known.
func _find_profile(base_id: String) -> ShownProfile:
	return _profiles[base_id].find_state() if base_id in _profiles else null


func _is_reading() -> bool:
	return _last_read != null and _last_read.reader.is_reading()


## Whose profile should be read next, by base id, or empty.
func _find_due() -> String:
	var next := ""
	for request: FourXJoinRequest in _known():
		var base_id := request.base_id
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
		_add_profile(due)
	_last_read = _profiles[due]
	_is_wanted = false
	_tried_ms[due] = _clock.ticks_ms()
	_earliest_read_ms = _clock.ticks_ms() + MS_BETWEEN_READS
	_last_read.read_again()


func _add_profile(base_id: String) -> void:
	var kept := _keeper.keep(PROFILE_PATH % base_id, _to_profile)
	kept.follows_orders = false
	kept.reader.patience_seconds = PATIENCE_SECONDS
	kept.reader.answered.connect(_on_profile_answered)
	_profiles[base_id] = kept


func _to_profile(answer: JsonRecord, at_ms: int) -> ShownProfile:
	var profile := ShownProfile.of(answer, at_ms)
	profile.old_from_ms = at_ms + PROFILE_LIFE_MS
	return profile


## Whoever isn't on the list any more was let in or turned away, or has given up.
func _on_taken(list: RequestList) -> void:
	var ids := list.requests.map(func(request: FourXJoinRequest) -> String: return request.base_id)
	for base_id: String in _profiles.keys():
		if base_id not in ids:
			_let_go(base_id)


func _on_answered(answer: Answer) -> void:
	if answer.is_final() and answer.code() == "NOT_IN_ALLIANCE":
		found_nobody_in.emit()


## A game that draws only when something has changed asks for the next one while this one is told.
func _on_profile_answered(_answer: Answer) -> void:
	if _is_wanted:
		_read_soon()


func _let_go(base_id: String) -> void:
	_keeper.let_go(_profiles[base_id])
	_profiles.erase(base_id)
	_tried_ms.erase(base_id)
