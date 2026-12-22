extends RefCounted
## Keeps the picture of the base that every question is answered from, and keeps it true.
##
## The server doesn't say when one of the player's own jobs is done or a store is full. Both follow
## from the clock, so an alarm is set for the next such moment, and then the base is read again.

## There is a newer base, or a job has ended in the one there is.
signal changed
## Told once for every job, also when it ended while the phone was asleep or offline.
signal job_finished(job: FourXJob)

const Answer := preload("../connection/answer.gd")
const Backoff := preload("../time/backoff.gd")
const BaseState := preload("base_state.gd")
const Clock := preload("../time/clock.gd")
const Courier := preload("../connection/courier.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Request := preload("../connection/request.gd")
const ServerClock := preload("../time/server_clock.gd")
const Stopwatch := preload("../time/stopwatch.gd")

const MS_PER_SECOND := 1000.0

## The phone's timers stop while it sleeps, so a long wait is cut into pieces to notice a sleep.
const LONGEST_WAIT_SECONDS := 5.0

## Reads for a full or empty store get further apart, up to this, as long as one only leads to the
## next. It keeps a base that goes back and forth from asking all the time.
const LONGEST_LIMIT_DELAY_SECONDS := 60.0

var state := BaseState.new()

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

var _is_reading := false
## When something last asked for a read, in ticks. Only a read that left after it can know about it.
var _outdated_ticks_ms := 0


func _init(courier: Courier, clock: Clock) -> void:
	_courier = courier
	_clock = clock
	_server_clock = ServerClock.new(clock)
	_awake = Stopwatch.new(clock)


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
		var research := ordered as FourXResearch
		if research:
			# The level before it can have ended after the order was given.
			research.level = newer.research_level_at(research.research_id, newer.as_of_ms)
		finished.append(ordered)

	_server_clock.learn(newer.as_of_ms, answer.sent_ticks_ms, answer.received_ticks_ms)
	state = newer
	# A job that takes no time has ended at the very moment the answer is from.
	_checked_ms = newer.as_of_ms - 1
	_limit_read_ms = maxi(newer.next_limit_ms(), _earliest_limit_read_ms)
	_tell(finished)
	return ""


## Gives an order on the base: a POST to `path` under it. `job` is what it starts, if it starts one.
func give_order(path: String, body: Dictionary, job: FourXJob = null) -> FourXResult:
	var request := Request.action("/bases/%s/%s" % [state.id, path], body)
	var answer := await _courier.deliver(request)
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
	_outdated_ticks_ms = _clock.ticks_ms()
	if _is_reading:
		_courier.hurry()
	elif not _is_stopped:
		@warning_ignore("missing_await")
		_read_until_current()


## Ends the keeping. Nothing is told after this.
func stop() -> void:
	_is_stopped = true
	if _alarm:
		_alarm.cancel()


func _read_until_current() -> void:
	_is_reading = true
	var is_current := false
	while not is_current and not _is_stopped:
		var answer := await _courier.deliver(Request.read("/bases/%s" % state.id), INF)
		is_current = answer.sent_ticks_ms >= _outdated_ticks_ms
		var problem := adopt(answer) if answer.is_ok() and not _is_stopped else ""
		if problem:
			push_error("4x-client can't read the base: %s" % problem)
	_is_reading = false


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
	_set_alarm()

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

	var next_ms := mini(state.next_job_end_after(_checked_ms), _limit_read_ms)
	var seconds := (next_ms - now_ms()) / MS_PER_SECOND
	_alarm = _clock.alarm_in(clampf(seconds, 0.0, LONGEST_WAIT_SECONDS))
	_alarm.rang.connect(_on_alarm)


func _on_alarm() -> void:
	var now := now_ms()
	var has_job_ended := state.next_job_end_after(_checked_ms) <= now
	var has_reached_limit := _limit_read_ms <= now
	var has_slept := _awake.has_jumped()
	_checked_ms = now

	if has_reached_limit:
		_limit_read_ms = BaseState.NEVER_MS
		_earliest_limit_read_ms = now + int(_limit_backoff.next_seconds() * MS_PER_SECOND)
	if has_slept:
		_awake = Stopwatch.new(_clock)

	if has_job_ended:
		_forget_limit_reads()
		_tell([])
	else:
		_set_alarm()
	if has_job_ended or has_reached_limit or has_slept:
		read_again()


func _forget_limit_reads() -> void:
	_earliest_limit_read_ms = 0
	_limit_backoff.reset()


func _ids_of(jobs: Array[FourXJob]) -> Array[String]:
	var ids: Array[String] = []
	for job: FourXJob in jobs:
		ids.append(job.id)
	return ids
