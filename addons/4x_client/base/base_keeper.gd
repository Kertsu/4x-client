extends RefCounted
## Keeps the picture of the base that every question is answered from, and keeps it true.
##
## The server doesn't say when one of the player's own jobs is done, a perk is over or a store is
## full. All of it follows from the clock, so an alarm is set for the next such moment, and then the
## base is read again.

## There is a newer base, or a job or perk has ended in the one there is.
signal changed
## An order has been decided, or a job has ended. What the server counts by that and keeps apart
## from the base, such as the progress of quests, may be old now. It comes before the news about it.
## The server doesn't count a perk that has run out.
signal moved_on
## Told once for every job, also when it ended while the phone was asleep or offline.
signal job_finished(job: FourXJob)
## The same for every perk, but not when it was used again or another one of its group took its
## place.
signal perk_ended(perk: FourXPerk)

const Answer := preload("../connection/answer.gd")
const Backoff := preload("../time/backoff.gd")
const BaseState := preload("base_state.gd")
const Clock := preload("../time/clock.gd")
const Courier := preload("../connection/courier.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Reader := preload("../connection/reader.gd")
const Request := preload("../connection/request.gd")
const ServerClock := preload("../time/server_clock.gd")
const Stopwatch := preload("../time/stopwatch.gd")

const MS_PER_SECOND := 1000.0

## The phone's timers stop while it sleeps, so a long wait is cut into pieces to notice a sleep.
const LONGEST_WAIT_SECONDS := 5.0

## Reads for a full or empty store get further apart, up to this, as long as one only leads to the
## next. It keeps a base that goes back and forth from asking all the time.
const LONGEST_LIMIT_DELAY_SECONDS := 60.0

## A server whose clock is a little behind doesn't count a job yet that has ended here. So things
## move on once more after each of these times.
const RECOUNTS_MS: Array[int] = [5_000, 60_000]

var state := BaseState.new()
## Reads the base.
var reader: Reader

var _courier: Courier
var _clock: Clock
var _server_clock: ServerClock
var _awake: Stopwatch
var _alarm: Clock.Alarm
var _is_stopped := false
## `func(item_id: String) -> String`. Only one perk of a group runs at a time.
var _perk_group_of: Callable

## Jobs and perks that ended up to this moment have been dealt with.
var _checked_ms := 0
## The jobs and perks in `state` that were told to have ended.
var _told: Array[String] = []
## Perks whose order isn't decided yet. The end of one that they may replace waits for that.
var _ordered_perks: Array[FourXPerk] = []

## When to read again because a store is full or empty, and the earliest that may be.
var _limit_read_ms := BaseState.NEVER_MS
var _earliest_limit_read_ms := 0
var _limit_backoff := Backoff.new(LONGEST_LIMIT_DELAY_SECONDS)

## When things move on once more because of a job that ended.
var _recounts_ms: Array[int] = []

## When the server may pay something into the base by itself, such as at the end of a day:
## `func(after_ms: int) -> int` gives the first such moment after another. The base doesn't say it.
var _next_payment: Callable
## The first such moment that the base in `state` doesn't have yet.
var _payment_ms := BaseState.NEVER_MS


## Without `perk_group_of`, every perk is a group of its own.
func _init(
	courier: Courier,
	clock: Clock,
	next_payment: Callable = Callable(),
	perk_group_of: Callable = str
) -> void:
	_courier = courier
	_clock = clock
	_next_payment = next_payment
	_perk_group_of = perk_group_of
	_server_clock = ServerClock.new(clock)
	_awake = Stopwatch.new(clock)
	reader = Reader.new(courier, clock)
	reader.answered.connect(_take)


## The time on the server. Everything about the base is measured in it.
func now_ms() -> int:
	return _server_clock.now_ms()


## Makes the base in `answer` the current one, and tells what is new. `ordered` is the job or perk
## that this answer says has started, if it is one to an order. Gives what is wrong with the answer,
## or an empty text.
func adopt(answer: Answer, ordered: FourXTimed = null) -> String:
	var ended: Array[FourXTimed] = []
	var problem := _learn(answer, ordered, ended)
	if not problem:
		_tell(ended)
	return problem


## The first half of `adopt`, which tells nothing yet. What isn't in the base any more is added to
## `ended`.
func _learn(answer: Answer, ordered: FourXTimed, ended: Array[FourXTimed]) -> String:
	var problems: Array[String] = []
	var newer := BaseState.of(JsonRecord.of(answer.body, "", problems))
	if not problems.is_empty():
		return problems[0]

	var over := ordered if ordered and not _is_under_way(ordered, newer) else null
	ended.append_array(_find_gone(newer, over))
	if over:
		over.ends_ms = newer.as_of_ms
		_correct_level(over, newer)
		ended.append(over)

	_server_clock.learn(newer.as_of_ms, answer.sent_ticks_ms, answer.received_ticks_ms)
	state = newer
	reader.path = "/bases/%s" % state.id
	# A job that takes no time has ended at the very moment the answer is from.
	_checked_ms = newer.as_of_ms - 1
	_limit_read_ms = maxi(newer.next_limit_ms(), _earliest_limit_read_ms)
	if _next_payment:
		_payment_ms = _next_payment.call(newer.as_of_ms)
	return ""


## Gives an order on the base: a POST to `path` under it. `started` is the job or perk that it
## starts, if it starts one.
func give_order(path: String, body: Dictionary, started: FourXTimed = null) -> FourXResult:
	var request := Request.action("/bases/%s/%s" % [state.id, path], body)
	if started is FourXPerk:
		_ordered_perks.append(started)
	var answer := await _courier.deliver(request)
	if started is FourXPerk:
		_ordered_perks.erase(started)

	if not answer.is_ok():
		moved_on.emit()
		if started is FourXPerk and not _find_ended().is_empty():
			_tell([])
		# It may have run after all, or the base isn't what the player was looking at.
		read_again()
		return FourXResult.refusal(answer.code(), answer.message())

	_forget_limit_reads()
	var ended: Array[FourXTimed] = []
	var problem := _learn(answer, started, ended)
	# Not sooner: a server inside the game answers the reads that this sets off at once, and those
	# would know the job before its order does.
	moved_on.emit()
	if problem:
		return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problem)

	_tell(ended)
	return FourXResult.success()


## Brings the picture up to date. Without a connection that happens as soon as there is one.
func read_again() -> void:
	reader.read_again()


## Ends the keeping. Nothing is told after this.
func stop() -> void:
	_is_stopped = true
	reader.stop()
	if _alarm:
		_alarm.cancel()


func _take(answer: Answer) -> void:
	var problem := adopt(answer) if answer.is_ok() else ""
	if problem:
		push_error("4x-client can't read the base: %s" % problem)


## What the newer state doesn't have any more, so it ended before the server wrote that. A job that
## should have run on was sped up, and a perk was ended by something else, such as a shield by an
## attack. `over` was ordered and is over already.
func _find_gone(newer: BaseState, over: FourXTimed) -> Array[FourXTimed]:
	var listed := _ids_of(newer.timed())
	var begun := _find_begun_perks(newer)
	if over is FourXPerk:
		begun.append(over)

	var gone := state.timed().filter(
		func(each: FourXTimed) -> bool:
			var id := _id_of(each)
			return id not in listed and id not in _told and not _is_replaced(each, begun)
	)
	for each: FourXTimed in gone:
		each.ends_ms = mini(each.ends_ms, newer.as_of_ms)

	return gone


func _find_begun_perks(newer: BaseState) -> Array[FourXPerk]:
	var known := _ids_of(state.timed())
	return newer.perks().filter(func(perk: FourXPerk) -> bool: return _id_of(perk) not in known)


## Whether one of the perks in `begun` took its place while it was still running.
func _is_replaced(each: FourXTimed, begun: Array[FourXPerk]) -> bool:
	if each is not FourXPerk:
		return false

	var perk: FourXPerk = each
	var group: String = _perk_group_of.call(perk.item_id)
	return begun.any(
		func(next: FourXPerk) -> bool:
			return _perk_group_of.call(next.item_id) == group and next.started_ms < perk.ends_ms
	)


## Whether what was ordered runs in `newer`. When the answer to an order got lost, it can be over by
## the time the order is sent again.
func _is_under_way(ordered: FourXTimed, newer: BaseState) -> bool:
	if ordered is FourXPerk:
		return newer.find_current(ordered) != null

	var job: FourXJob = ordered
	return _has_started(job, newer)


## Whether `ordered` is among the jobs that `newer` has and the current state doesn't.
func _has_started(ordered: FourXJob, newer: BaseState) -> bool:
	var known := _ids_of(state.timed())
	return newer.jobs().any(
		func(job: FourXJob) -> bool: return job.id not in known and job.is_like(ordered)
	)


## Gives a job that is over the level the base has now. The level before it can have ended after the
## order was given.
func _correct_level(ordered: FourXTimed, newer: BaseState) -> void:
	if ordered is FourXBuild:
		var build: FourXBuild = ordered
		build.level = newer.level_at(build.building_id, build.slot, newer.as_of_ms)
	elif ordered is FourXResearch:
		var research: FourXResearch = ordered
		research.level = newer.research_level_at(research.research_id, newer.as_of_ms)


## Tells what is new: the base, then `ended` and what in the base has ended by now, in the order it
## ended.
func _tell(ended: Array[FourXTimed]) -> void:
	ended.append_array(_find_ended())
	ended.sort_custom(
		func(left: FourXTimed, right: FourXTimed) -> bool: return left.ends_ms < right.ends_ms
	)

	var listed := _ids_of(state.timed())
	_told.append_array(_ids_of(ended))
	_told = _told.filter(func(id: String) -> bool: return id in listed)
	var has_job := ended.any(func(each: FourXTimed) -> bool: return each is FourXJob)
	if has_job:
		_plan_recounts()
	_set_alarm()

	if not _is_stopped and has_job:
		moved_on.emit()
	if not _is_stopped:
		changed.emit()
	for each: FourXTimed in ended:
		if _is_stopped:
			return
		if each is FourXPerk:
			perk_ended.emit(each)
		else:
			job_finished.emit(each)


## What in the base has ended by now and wasn't told.
func _find_ended() -> Array[FourXTimed]:
	var now := now_ms()
	return state.timed().filter(
		func(each: FourXTimed) -> bool:
			return (
				each.ends_ms <= now
				and _id_of(each) not in _told
				and not _is_replaced(each, _ordered_perks)
			)
	)


func _set_alarm() -> void:
	if _alarm:
		_alarm.cancel()
	if _is_stopped:
		return

	var next_ms := mini(state.next_end_after(_checked_ms), mini(_limit_read_ms, _payment_ms))
	for recount_ms: int in _recounts_ms:
		next_ms = mini(next_ms, recount_ms)
	var seconds := (next_ms - now_ms()) / MS_PER_SECOND
	_alarm = _clock.alarm_in(clampf(seconds, 0.0, LONGEST_WAIT_SECONDS))
	_alarm.rang.connect(_on_alarm)


func _on_alarm() -> void:
	var now := now_ms()
	var has_job_ended := state.next_job_end_after(_checked_ms) <= now
	var has_ended := state.next_end_after(_checked_ms) <= now
	var has_reached_limit := _limit_read_ms <= now
	var is_paid := _payment_ms <= now
	var has_recount := _recounts_ms.any(func(moment_ms: int) -> bool: return moment_ms <= now)
	var has_slept := _awake.has_jumped()
	_checked_ms = now

	if has_reached_limit:
		_limit_read_ms = BaseState.NEVER_MS
		_earliest_limit_read_ms = now + int(_limit_backoff.next_seconds() * MS_PER_SECOND)
	if has_recount:
		_recounts_ms = _recounts_ms.filter(func(moment_ms: int) -> bool: return moment_ms > now)
		moved_on.emit()
	if is_paid:
		_payment_ms = BaseState.NEVER_MS
	if has_slept:
		_awake = Stopwatch.new(_clock)

	if has_job_ended:
		moved_on.emit()
	if has_ended:
		_forget_limit_reads()
		_tell([])
	else:
		_set_alarm()
	if has_ended or has_reached_limit or is_paid or has_slept:
		read_again()


## Only for the last job that ended: a server that counts it by then also counts those before it.
func _plan_recounts() -> void:
	_recounts_ms = []
	for delay_ms: int in RECOUNTS_MS:
		_recounts_ms.append(now_ms() + delay_ms)


func _forget_limit_reads() -> void:
	_earliest_limit_read_ms = 0
	_limit_backoff.reset()


func _ids_of(all: Array[FourXTimed]) -> Array[String]:
	var ids: Array[String] = []
	for each: FourXTimed in all:
		ids.append(_id_of(each))
	return ids


## Tells one from every other. The server gives a perk no id, but it is used only once in a moment.
func _id_of(each: FourXTimed) -> String:
	if each is FourXPerk:
		var perk: FourXPerk = each
		return "%s at %d" % [perk.item_id, perk.started_ms]

	var job: FourXJob = each
	return job.id
