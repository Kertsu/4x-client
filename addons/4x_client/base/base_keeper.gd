extends RefCounted
## Keeps the picture of the base that every question is answered from, and keeps it true.
##
## The server doesn't say when one of the player's own jobs is done, a perk is over or a store is
## full. All of it follows from the clock, so an alarm is set for the next such moment, and then the
## base is read again.

## There is a newer base, or in the one there is a job or perk has ended or a march has moved.
signal changed
## The base in `state` is the first one from a server with another pack. It comes before all other
## news about it.
signal pack_changed
## An order has been decided, a job has ended, or a march has moved. What the server counts by that
## and keeps apart from the base, such as the progress of quests, may be old now. It comes before
## the news about it.
## The server doesn't count a perk that has run out.
signal moved_on
## Told once for every job, also when it ended while the phone was asleep or offline.
signal job_finished(job: FourXJob)
## The same for every perk, but not when it was used again or another one of its group took its
## place.
signal perk_ended(perk: FourXPerk)
## The same for every march that has reached its target, for every one that has left a node where it
## gathered, and for every one that is home. These wait until the base in `state` has what came of
## it, because only the server knows that.
signal march_arrived(march: FourXMarch)
signal march_gathered(march: FourXMarch)
signal march_returned(march: FourXMarch)
## The phone has slept, or its clock was changed. It comes before the base is read for that.
signal slept

const Answer := preload("../connection/answer.gd")
const Backoff := preload("../time/backoff.gd")
const BaseState := preload("base_state.gd")
const Clock := preload("../time/clock.gd")
const Courier := preload("../connection/courier.gd")
const JsonRecord := preload("../shared/json_record.gd")
const MarchMoves := preload("march_moves.gd")
const Reader := preload("../connection/reader.gd")
const Request := preload("../connection/request.gd")
const ServerClock := preload("../time/server_clock.gd")
const Stopwatch := preload("../time/stopwatch.gd")
const Uuid := preload("../shared/uuid.gd")

const MS_PER_SECOND := 1000.0

## The phone's timers stop while it sleeps, so a long wait is cut into pieces to notice a sleep.
const LONGEST_WAIT_SECONDS := 5.0

## Reads for a full or empty store get further apart, up to this, as long as one only leads to the
## next. It keeps a base that goes back and forth from asking all the time.
const LONGEST_LIMIT_DELAY_SECONDS := 60.0

## A server whose clock is a little behind doesn't count a job yet that has ended here, or a march
## that has arrived. So things move on once more after each of these times.
const RECOUNTS_MS: Array[int] = [5_000, 60_000]

## While a march gathers, the base is read this long after the last answer. Nobody tells when
## another player comes for the node, and then the march can be driven off or have fewer units. It
## is no shorter because a march can gather for hours, and whoever watches its node on the map hears
## of it sooner, see `map_pieces.gd`.
const LOOK_AFTER_MS := 30_000

var state := BaseState.new()
## Reads the base.
var reader: Reader
## To call with every answer that has a base, before that base counts: `func(answer: Answer) ->
## bool`. It is true when everything goes by another pack from this base on.
var changes_pack: Callable

var _courier: Courier
var _clock: Clock
var _server_clock: ServerClock
var _awake: Stopwatch
var _alarm: Clock.Alarm
var _is_stopped := false
## Whether `pack_changed` is still to come for `state`.
var _is_pack_change_untold := false
## `func(item_id: String) -> String`. Only one perk of a group runs at a time.
var _perk_group_of: Callable

## Jobs and perks that ended up to this moment have been dealt with.
var _checked_ms := 0
## The jobs and perks in `state` that were told to have ended.
var _told: Array[String] = []
## Perks whose order isn't decided yet. The end of one that they may replace waits for that.
var _ordered_perks: Array[FourXPerk] = []
## Whether `state` has all that orders with a callable as their body did. After one that ended
## undecided, only the next base says so.
var _is_state_sure := true
## How many such orders aren't decided yet.
var _repeating_orders := 0
var _march_moves := MarchMoves.new()
## What marches did up to `state` and wasn't told yet.
var _moves: Array[MarchMoves.Move] = []

## When to read again because a store is full or empty, and the earliest that may be.
var _limit_read_ms := BaseState.NEVER_MS
var _earliest_limit_read_ms := 0
var _limit_backoff := Backoff.new(LONGEST_LIMIT_DELAY_SECONDS)

## When the last look at a march that gathers was due.
var _looked_ms := 0

## When things move on once more because of a job that ended or a march that moved.
var _recounts_ms: Array[int] = []

## When the server may pay something into the base by itself, such as at the end of a day:
## `func(after_ms: int) -> int` gives the first such moment after another. The base doesn't say it.
## It can give another one at any time, so it is asked whenever the alarm is set.
var _next_payment: Callable
## Whether the base is being read because of such a moment.
var _is_payment_awaited := false


## Something to tell, and when it happened.
class News:
	extends RefCounted
	var at_ms: int
	var tell: Callable

	func _init(happened_ms: int, telling: Callable) -> void:
		at_ms = happened_ms
		tell = telling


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


## Takes the first base of a player who comes in. It tells nothing before `tell_first`, so that
## everybody can listen by then. Gives what is wrong with the answer, or an empty text.
func begin(answer: Answer) -> String:
	return _learn(answer, null, [])


## Tells of that base, and what has ended since the server gave it.
func tell_first() -> void:
	_tell([])


## The first half of `adopt`, which tells nothing yet. What isn't in the base any more is added to
## `ended`, and what marches did waits in `_moves`.
func _learn(answer: Answer, ordered: FourXTimed, ended: Array[FourXTimed]) -> String:
	var problems: Array[String] = []
	var newer := BaseState.of(JsonRecord.of(answer.body, "", problems))
	if not problems.is_empty():
		return problems[0]
	if changes_pack.is_valid() and changes_pack.call(answer):
		_is_pack_change_untold = true

	var over := ordered if ordered and not _is_under_way(ordered, newer) else null
	ended.append_array(_find_gone(newer, over))
	if over:
		over.ends_ms = newer.as_of_ms
		_correct_level(over, newer)
		ended.append(over)
	_moves.append_array(_march_moves.between(state, newer))

	_server_clock.learn(newer.as_of_ms, answer.sent_ticks_ms, answer.received_ticks_ms)
	state = newer
	if not _is_state_sure:
		# The answer to another order can say so while the read still fails.
		reader.is_awaited = false
	_is_state_sure = true
	reader.path = "/bases/%s" % state.id
	# A job that takes no time has ended at the very moment the answer is from.
	_checked_ms = newer.as_of_ms - 1
	_limit_read_ms = maxi(newer.next_limit_ms(), _earliest_limit_read_ms)
	_is_payment_awaited = false
	return ""


## Gives an order whose answer is the base: a POST to `path` under it, or another method. `started`
## is the job or perk that it starts, if it starts one. `body` can be a callable, see `Request`, for
## an order that says again what is in `state`. It waits until that is sure to be true.
## `content` gets all that the server answered, for an order that has something beside the base.
func give_order(
	path: String,
	body: Variant,
	started: FourXTimed = null,
	method: String = Request.POST,
	content: Dictionary = {}
) -> FourXResult:
	var address := "/bases/%s/%s" % [state.id, path]
	var request := Request.action(address, body, Uuid.random(), method)
	if body is Callable:
		request.can_write_body = _can_repeat_state
		_repeating_orders += 1
		if not _is_state_sure:
			_read_for_orders()
			# Whoever heard of the new base can have signed the player out.
			if _is_stopped:
				return FourXResult.refusal(FourXResult.NO_ANSWER)
	if started is FourXPerk:
		_ordered_perks.append(started)
	var answer := await _courier.deliver(request)
	if body is Callable:
		_repeating_orders -= 1
	if started is FourXPerk:
		_ordered_perks.erase(started)

	if not answer.is_ok():
		moved_on.emit()
		if started is FourXPerk and not _find_ended().is_empty():
			_tell([])
		# It may have run after all, or the base isn't what the player was looking at.
		if body is Callable and not answer.is_final():
			_is_state_sure = false
		_read_for_orders()
		return FourXResult.refusal(answer.code(), answer.message())

	content.merge(answer.body)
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


func _can_repeat_state() -> bool:
	return _is_state_sure


## Reads the base, before what nobody waits for if an order has to know it. Only then, because a
## read that fails would hold up those of the parts.
func _read_for_orders() -> void:
	if not _is_state_sure:
		reader.is_awaited = _repeating_orders > 0
	read_again()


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


## Tells what is new: the base, then `ended`, what in the base has ended by now and what marches
## did, in the order in which it happened.
func _tell(ended: Array[FourXTimed]) -> void:
	# Taken out first, because whoever hears of something can bring in the next base.
	var moves := _moves
	_moves = []
	ended.append_array(_find_ended())
	var listed := _ids_of(state.timed())
	_told.append_array(_ids_of(ended))
	_told = _told.filter(func(id: String) -> bool: return id in listed)

	var news := _to_news(ended, moves)
	var has_job := ended.any(func(each: FourXTimed) -> bool: return each is FourXJob)
	var does_count := has_job or not moves.is_empty()
	if does_count:
		_plan_recounts()
	_set_alarm()

	if _is_pack_change_untold:
		_is_pack_change_untold = false
		pack_changed.emit()
	if not _is_stopped and does_count:
		moved_on.emit()
	if not _is_stopped:
		changed.emit()
	for each: News in news:
		if not _is_stopped:
			each.tell.call()


func _to_news(ended: Array[FourXTimed], moves: Array[MarchMoves.Move]) -> Array[News]:
	var news: Array[News] = []
	for each: FourXTimed in ended:
		var told := perk_ended if each is FourXPerk else job_finished
		news.append(News.new(each.ends_ms, told.emit.bind(each)))
	for move: MarchMoves.Move in moves:
		news.append(News.new(move.at_ms, _signal_of(move).emit.bind(move.march)))

	# What happened at the same moment stays in this order.
	var listed := news.duplicate()
	news.sort_custom(
		func(left: News, right: News) -> bool:
			if left.at_ms == right.at_ms:
				return listed.find(left) < listed.find(right)
			return left.at_ms < right.at_ms
	)
	return news


func _signal_of(move: MarchMoves.Move) -> Signal:
	if move.reached == MarchMoves.ARRIVED:
		return march_arrived
	return march_gathered if move.reached == MarchMoves.LEFT_NODE else march_returned


## What in the base has ended by now and wasn't told.
func _find_ended() -> Array[FourXTimed]:
	# Whoever heard that things moved on can have freed the client, and `_perk_group_of` with it.
	if _is_stopped:
		return []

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

	var next_ms := mini(state.next_end_after(_checked_ms), mini(_limit_read_ms, _next_payment_ms()))
	next_ms = mini(next_ms, mini(state.next_move_after(_checked_ms), _next_look_ms()))
	for recount_ms: int in _recounts_ms:
		next_ms = mini(next_ms, recount_ms)
	var seconds := (next_ms - now_ms()) / MS_PER_SECOND
	_alarm = _clock.alarm_in(clampf(seconds, 0.0, LONGEST_WAIT_SECONDS))
	_alarm.rang.connect(_on_alarm)


func _on_alarm() -> void:
	var now := now_ms()
	var has_job_ended := state.next_job_end_after(_checked_ms) <= now
	var has_march_moved := state.next_move_after(_checked_ms) <= now
	var has_ended := state.next_end_after(_checked_ms) <= now or has_march_moved
	var has_reached_limit := _limit_read_ms <= now
	var is_paid := _next_payment_ms() <= now
	var is_look_due := _next_look_ms() <= now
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
		_is_payment_awaited = true
	if is_look_due:
		_looked_ms = now
	if has_slept:
		_awake = Stopwatch.new(_clock)
		slept.emit()

	if has_job_ended or has_march_moved:
		moved_on.emit()
	if has_ended:
		_forget_limit_reads()
		_tell([])
	else:
		_set_alarm()
	# A read that is still under way, such as without a connection, is look enough.
	var is_look_missing := is_look_due and not reader.is_reading()
	if has_ended or has_reached_limit or is_paid or has_slept or is_look_missing:
		read_again()


## The first payment that the base in `state` doesn't have yet.
func _next_payment_ms() -> int:
	if not _next_payment or _is_payment_awaited:
		return BaseState.NEVER_MS

	return _next_payment.call(state.as_of_ms)


## By the time of the last answer, so that every other read counts as a look.
func _next_look_ms() -> int:
	if not state.is_gathering_at(now_ms()):
		return BaseState.NEVER_MS

	return maxi(state.as_of_ms, _looked_ms) + LOOK_AFTER_MS


## Only for the last of them: a server that counts it by then also counts those before it.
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
