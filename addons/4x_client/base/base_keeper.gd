extends RefCounted
## Keeps the picture of the base that every question is answered from, and keeps it true.
##
## The server doesn't say when one of the player's own jobs is done or a store is full. Both follow
## from the clock, so an alarm is set for the next such moment, and then the base is read again.

## There is a newer base, or a job has ended in the one there is.
signal changed
## An order has been decided, or a job has ended. What the server counts by that and keeps apart
## from the base, such as the progress of quests, may be old now. It comes before the news about it.
signal moved_on
## Told once for every job, also when it ended while the phone was asleep or offline.
signal job_finished(job: FourXJob)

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

## Jobs that ended up to this moment have been dealt with.
var _checked_ms := 0
## The jobs in `state` that were told to be finished.
var _told: Array[String] = []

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


func _init(courier: Courier, clock: Clock, next_payment: Callable = Callable()) -> void:
	_courier = courier
	_clock = clock
	_next_payment = next_payment
	_server_clock = ServerClock.new(clock)
	_awake = Stopwatch.new(clock)
	reader = Reader.new(courier, clock)
	reader.answered.connect(_take)


## The time on the server. Everything about the base is measured in it.
func now_ms() -> int:
	return _server_clock.now_ms()


## Makes the base in `answer` the current one. `ordered` is the job that this answer says has
## started, if it is one to an order. Gives what is wrong with the answer, or an empty text.
func adopt(answer: Answer, ordered: FourXJob = null) -> String:
	var problems: Array[String] = []
	var newer := BaseState.of(JsonRecord.of(answer.body, "", problems))
	if not problems.is_empty():
		return problems[0]

	var finished := _find_gone(newer)
	if ordered and not _has_started(ordered, newer):
		ordered.ends_ms = newer.as_of_ms
		_correct_level(ordered, newer)
		finished.append(ordered)

	_server_clock.learn(newer.as_of_ms, answer.sent_ticks_ms, answer.received_ticks_ms)
	state = newer
	reader.path = "/bases/%s" % state.id
	# A job that takes no time has ended at the very moment the answer is from.
	_checked_ms = newer.as_of_ms - 1
	_limit_read_ms = maxi(newer.next_limit_ms(), _earliest_limit_read_ms)
	if _next_payment:
		_payment_ms = _next_payment.call(newer.as_of_ms)
	_tell(finished)
	return ""


## Gives an order on the base: a POST to `path` under it. `job` is what it starts, if it starts one.
func give_order(path: String, body: Dictionary, job: FourXJob = null) -> FourXResult:
	var request := Request.action("/bases/%s/%s" % [state.id, path], body)
	var answer := await _courier.deliver(request)
	moved_on.emit()
	if not answer.is_ok():
		# It may have run after all, or the base isn't what the player was looking at.
		read_again()
		return FourXResult.refusal(answer.code(), answer.message())

	_forget_limit_reads()
	var problem := adopt(answer, job)
	if problem:
		return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problem)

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


## Jobs the newer state doesn't have any more, so they ended before the server wrote it. One that
## should have run on was sped up.
func _find_gone(newer: BaseState) -> Array[FourXJob]:
	var listed := _ids_of(newer.jobs())
	var gone := state.jobs().filter(
		func(job: FourXJob) -> bool: return job.id not in listed and job.id not in _told
	)
	for job: FourXJob in gone:
		job.ends_ms = mini(job.ends_ms, newer.as_of_ms)

	return gone


## Whether `ordered` is among the jobs that `newer` has and the current state doesn't. When the
## answer to an order got lost, the job can be over by the time the order is sent again.
func _has_started(ordered: FourXJob, newer: BaseState) -> bool:
	var known := _ids_of(state.jobs())
	return newer.jobs().any(
		func(job: FourXJob) -> bool: return job.id not in known and job.is_like(ordered)
	)


## Gives a job that is over the level the base has now. The level before it can have ended after the
## order was given.
func _correct_level(ordered: FourXJob, newer: BaseState) -> void:
	if ordered is FourXBuild:
		var build: FourXBuild = ordered
		build.level = newer.level_at(build.building_id, build.slot, newer.as_of_ms)
	elif ordered is FourXResearch:
		var research: FourXResearch = ordered
		research.level = newer.research_level_at(research.research_id, newer.as_of_ms)


## Tells what is new: the base, then `finished` and the jobs in it that have ended by now, in the
## order they ended.
func _tell(finished: Array[FourXJob]) -> void:
	var now := now_ms()
	for job: FourXJob in state.jobs():
		if job.ends_ms <= now and job.id not in _told:
			finished.append(job)
	finished.sort_custom(
		func(left: FourXJob, right: FourXJob) -> bool: return left.ends_ms < right.ends_ms
	)

	var listed := _ids_of(state.jobs())
	_told.append_array(_ids_of(finished))
	_told = _told.filter(func(id: String) -> bool: return id in listed)
	if not finished.is_empty():
		_plan_recounts()
	_set_alarm()

	if not _is_stopped and not finished.is_empty():
		moved_on.emit()
	if not _is_stopped:
		changed.emit()
	for job: FourXJob in finished:
		if not _is_stopped:
			job_finished.emit(job)


func _set_alarm() -> void:
	if _alarm:
		_alarm.cancel()
	if _is_stopped:
		return

	var next_ms := mini(state.next_job_end_after(_checked_ms), mini(_limit_read_ms, _payment_ms))
	for recount_ms: int in _recounts_ms:
		next_ms = mini(next_ms, recount_ms)
	var seconds := (next_ms - now_ms()) / MS_PER_SECOND
	_alarm = _clock.alarm_in(clampf(seconds, 0.0, LONGEST_WAIT_SECONDS))
	_alarm.rang.connect(_on_alarm)


func _on_alarm() -> void:
	var now := now_ms()
	var has_job_ended := state.next_job_end_after(_checked_ms) <= now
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
		_forget_limit_reads()
		moved_on.emit()
		_tell([])
	else:
		_set_alarm()
	if has_job_ended or has_reached_limit or is_paid or has_slept:
		read_again()


## Only for the last job that ended: a server that counts it by then also counts those before it.
func _plan_recounts() -> void:
	_recounts_ms = []
	for delay_ms: int in RECOUNTS_MS:
		_recounts_ms.append(now_ms() + delay_ms)


func _forget_limit_reads() -> void:
	_earliest_limit_read_ms = 0
	_limit_backoff.reset()


func _ids_of(jobs: Array[FourXJob]) -> Array[String]:
	var ids: Array[String] = []
	for job: FourXJob in jobs:
		ids.append(job.id)
	return ids
