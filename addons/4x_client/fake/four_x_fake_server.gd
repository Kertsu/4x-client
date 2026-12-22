class_name FourXFakeServer
extends FourXConnection
## A server inside the game, to build and try screens without running 4x-engine.
##
## It keeps one player's base by the engine's rules, with what the client can do so far. Put it in
## the state you want to see, before or while playing: the client hears about it and reads the base
## again. Nothing is stored, so every run starts with a new base.

const BaseState := preload("../base/base_state.gd")
const Clock := preload("../time/clock.gd")
const FakeBase := preload("fake_base.gd")
const FakeSessions := preload("fake_sessions.gd")
const FakeStreak := preload("fake_streak.gd")
const GameDay := preload("../time/game_day.gd")
const ItemRules := preload("../item/item_rules.gd")
const Pack := preload("../pack/pack.gd")
const PackSource := preload("../pack/pack_source.gd")
const ResearchRules := preload("../research/research_rules.gd")
const SystemClock := preload("../time/system_clock.gd")
const TrainingRules := preload("../training/training_rules.gd")
const UpgradeRules := preload("../building/upgrade_rules.gd")
const Uuid := preload("../shared/uuid.gd")

const MS_PER_SECOND := 1000

const CREATED := 201
const FOUND := 200
const BAD_REQUEST := 400
const NOT_FOUND := 404
const CONFLICT := 409

## What the engine asks a client to wait when it is busy.
const BUSY_RETRY_AFTER := "2"

## While false, nothing that is sent gets an answer.
var is_reachable := true:
	set(value):
		is_reachable = value
		doorbell_rang.emit()

## While true, every request is sent back with the question to try again later.
var is_busy := false:
	set(value):
		is_busy = value
		doorbell_rang.emit()

## How long every answer takes.
var answer_delay_seconds := 0.0

var _pack: Pack
var _clock: Clock
## How far the server's time is ahead of the ticks of the clock.
var _ahead_of_ticks_ms: int

var _base: FakeBase
var _is_founded := false
var _sessions := FakeSessions.new()
## The keys of everything that has run.
var _done_keys: Array[String] = []
## What was answered to those that don't show the base, by their key.
var _results: Dictionary[String, Dictionary] = {}

var _is_next_answer_lost := false
var _next_refusal := ""


## [param pack] is the pack to play with, the same one the client gets.
func _init(pack: PackSource, clock: Clock = null) -> void:
	_pack = Pack.new(pack)
	for problem: String in _pack.problems:
		push_error("The fake server can't read the pack: %s" % problem)

	_clock = clock if clock else SystemClock.new()
	_ahead_of_ticks_ms = _clock.wall_ms() - _clock.ticks_ms()
	_base = FakeBase.founded(_pack, _now_ms())


## It forgets everybody when the game is closed.
func address() -> String:
	return ""


func send(request: Request) -> Answer:
	if answer_delay_seconds > 0.0:
		var alarm := _clock.alarm_in(answer_delay_seconds)
		await alarm.rang
	if not is_reachable:
		return Answer.none()
	if is_busy:
		return Answer.of(
			Answer.BUSY,
			JSON.stringify({"error": "SERVER_BUSY", "message": "the server is busy, try again"}),
			BUSY_RETRY_AFTER
		)

	var answer := _handle(request)
	if _is_next_answer_lost:
		_is_next_answer_lost = false
		return Answer.none()
	return answer


func set_amount(resource_id: String, amount: float) -> void:
	_change(func(base: FakeBase) -> void: base.amounts[resource_id] = amount)


## Fills every store to its limit.
func fill_storage() -> void:
	var resources := _base.settled_to(_now_ms()).to_state()
	for resource_id: String in _pack.resources:
		if not is_inf(resources.storage_of(resource_id)):
			set_amount(resource_id, resources.storage_of(resource_id))


func set_level(building_id: String, level: int) -> void:
	_change(func(base: FakeBase) -> void: base.levels[building_id] = level)


func set_units(unit_id: String, count: int) -> void:
	_change(func(base: FakeBase) -> void: base.units[unit_id] = count)


func set_items(item_id: String, count: int) -> void:
	_change(func(base: FakeBase) -> void: base.items[item_id] = count)


## Meets what an order needs, and adds the queues this level gives. What else the research improves
## isn't part of the fake server.
func set_research(research_id: String, level: int) -> void:
	_change(func(base: FakeBase) -> void: base.research[research_id] = level)


## Makes [param days] daily rewards in a row the player's streak, the last one claimed yesterday. So
## today's is waiting.
func set_streak(days: int) -> void:
	_change(
		func(base: FakeBase) -> void:
			base.streak = FakeStreak.new(days, _now_ms() - GameDay.MS_PER_DAY)
	)


## Lets an upgrade to the next level end in [param seconds], without asking what it costs or needs.
func add_build(building_id: String, seconds: float) -> void:
	_change(
		func(base: FakeBase) -> void:
			var level := base.levels[building_id] + 1
			base.builds.append(FourXBuild.new(Uuid.random(), _ms_in(seconds), building_id, level))
	)


## Lets [param count] units be ready in [param seconds], without asking what they cost or need.
func add_training(unit_id: String, count: int, seconds: float) -> void:
	_change(
		func(base: FakeBase) -> void:
			base.trainings.append(FourXTraining.new(Uuid.random(), _ms_in(seconds), unit_id, count))
	)


## Lets a research reach its next level in [param seconds], without asking what it costs or needs.
func add_research(research_id: String, seconds: float) -> void:
	_change(
		func(base: FakeBase) -> void:
			var level: int = base.research.get(research_id, 0) + 1
			base.researches.append(
				FourXResearch.new(Uuid.random(), _ms_in(seconds), research_id, level)
			)
	)


## Moves the server's time on, as if the phone had been asleep for that long.
func skip(seconds: float) -> void:
	_ahead_of_ticks_ms += int(seconds * MS_PER_SECOND)
	doorbell_rang.emit()


## The next request still runs, but its answer gets lost on the way back.
func lose_next_answer() -> void:
	_is_next_answer_lost = true


## Refuses the next order with [param code], to see what a screen makes of it.
func refuse_next_order(code: String) -> void:
	_next_refusal = code


## Ends the player's session for one of the engine's reasons. By default they continued on another
## phone.
func end_session(reason: String = "signed-in-elsewhere") -> void:
	_sessions.end(reason)
	doorbell_rang.emit()


func _now_ms() -> int:
	return _clock.ticks_ms() + _ahead_of_ticks_ms


func _ms_in(seconds: float) -> int:
	return _now_ms() + int(seconds * MS_PER_SECOND)


func _change(change: Callable) -> void:
	_base = _base.settled_to(_now_ms())
	change.call(_base)
	doorbell_rang.emit()


func _handle(request: Request) -> Answer:
	if request.path == "/auth/sign-in":
		return _sign_in(request)
	if request.path == "/auth/refresh":
		var refresh_token: String = request.body.refreshToken
		return _sessions.refresh(refresh_token, _now_ms())

	var refusal := _sessions.find_refusal(request.token, _now_ms())
	return refusal if refusal else _handle_player(request)


func _handle_player(request: Request) -> Answer:
	var steps := request.path.split("/", false)
	if request.method == Request.POST and request.path == "/bases":
		return _found_base(request)
	if request.path == "/accounts/me/bases":
		return _list_bases()
	if steps.size() < 2 or steps[0] != "bases" or steps[1] != _base.id or not _is_founded:
		return _refuse(NOT_FOUND, "NOT_FOUND", "base not found")
	if request.method == Request.GET and steps[-1] == "sign-in":
		return _give(FakeStreak.to_view(_pack, _base, _now_ms()))
	if request.method == Request.GET:
		return _show_base(FOUND)

	return _take_order(request, steps.slice(2))


## A new player gets a new base, and the one before is gone.
func _sign_in(request: Request) -> Answer:
	var guest_secret: String = request.body.credential
	if _is_founded and not _sessions.knows(guest_secret):
		_base = FakeBase.founded(_pack, _now_ms())
		_is_founded = false

	return _sessions.sign_in(guest_secret, _now_ms())


func _found_base(request: Request) -> Answer:
	if _is_founded and request.key not in _done_keys:
		return _refuse(CONFLICT, "BASE_LIMIT_REACHED", "this account already has a base")

	_is_founded = true
	_done_keys.append(request.key)
	return _show_base(CREATED)


func _list_bases() -> Answer:
	var bases := [{"baseId": _base.id}] if _is_founded else []
	return Answer.of(FOUND, JSON.stringify({"bases": bases}))


## `steps` is the path under the base.
func _take_order(request: Request, steps: PackedStringArray) -> Answer:
	var order := steps[0]
	var done := FOUND if order == "items" else CREATED
	if request.key in _results:
		return _give(_results[request.key])
	if request.key in _done_keys:
		return _show_base(done)
	if _next_refusal:
		var code := _next_refusal
		_next_refusal = ""
		return _refuse(CONFLICT, code, "refused on request")

	var settled := _base.settled_to(_now_ms())
	var body: Dictionary = request.body if request.body else {}
	var refusal: Answer
	match order:
		"builds":
			var building_id: String = body.buildingId
			refusal = _start_upgrade(settled, building_id)
		"training":
			var unit_id: String = body.unitId
			var count: int = body.count
			refusal = _start_training(settled, unit_id, count)
		"research":
			var research_id: String = body.researchId
			refusal = _start_research(settled, research_id)
		"items":
			refusal = _use_item(settled, steps[1], body)
		"sign-in":
			refusal = _claim_daily_reward(settled, request.key)
		_:
			refusal = _refuse(NOT_FOUND, "Not Found", "Route POST:%s not found" % request.path)
	if refusal:
		return refusal

	_base = settled
	_done_keys.append(request.key)
	if request.key in _results:
		return _give(_results[request.key])
	# Like the engine, it shows a job that takes no time as one that ends right now.
	return _show(done, _base)


## Null when it has started.
func _start_upgrade(base: FakeBase, building_id: String) -> Answer:
	var missing := UpgradeRules.missing(_pack, base.to_state(), building_id, _now_ms())
	if not missing.is_empty():
		return _refuse_for(missing[0])

	var next := _pack.buildings[building_id].find_level(base.levels[building_id] + 1)
	base.pay(next.cost, next.item_cost, 1)
	base.builds.append(
		FourXBuild.new(
			Uuid.random(), _ms_in(next.build_seconds), building_id, base.levels[building_id] + 1
		)
	)
	return null


## Null when it has started.
func _start_training(base: FakeBase, unit_id: String, count: int) -> Answer:
	var missing := TrainingRules.missing(_pack, base.to_state(), unit_id, count, _now_ms())
	if not missing.is_empty():
		return _refuse_for(missing[0])

	var unit := _pack.units[unit_id]
	base.pay(unit.cost, unit.item_cost, count)
	base.trainings.append(
		FourXTraining.new(Uuid.random(), _ms_in(unit.train_seconds * count), unit_id, count)
	)
	return null


## Null when it has started.
func _start_research(base: FakeBase, research_id: String) -> Answer:
	var missing := ResearchRules.missing(_pack, base.to_state(), research_id, _now_ms())
	if not missing.is_empty():
		return _refuse_for(missing[0])

	var level: int = base.research.get(research_id, 0) + 1
	var next := _pack.research[research_id].find_level(level)
	base.pay(next.cost, next.item_cost, 1)
	base.researches.append(
		FourXResearch.new(Uuid.random(), _ms_in(next.research_seconds), research_id, level)
	)
	return null


## Null when it has been used.
func _use_item(base: FakeBase, item_id: String, body: Dictionary) -> Answer:
	var count: int = body.count
	var state := base.to_state()
	var job := _find_target(state, body)
	var missing := ItemRules.missing(_pack, state, item_id, count, job, _now_ms())
	if not missing.is_empty():
		return _refuse_for(missing[0])

	var item := _pack.items[item_id]
	base.pay({}, {item_id: 1}, count)
	base.credit(item.resources, count)
	if job:
		base.speed_up(job.id, item.seconds * count)
	return null


## The job an item is for: its queue and its id both have to be right. Null without one.
func _find_target(base: BaseState, body: Dictionary) -> FourXJob:
	if "target" not in body:
		return null

	var target: Dictionary = body.target
	var job_id: String = target.jobId
	var job := base.find_job(job_id)
	return job if job and job.queue() == target.queue else null


## Null when it was given.
func _claim_daily_reward(base: FakeBase, key: String) -> Answer:
	var problem := FakeStreak.problem(_pack, base, _now_ms())
	if problem:
		var status := NOT_FOUND if problem == "SIGN_IN_DISABLED" else CONFLICT
		return _refuse(status, problem, "refused for the daily reward")

	_results[key] = FakeStreak.claim(_pack, base, _now_ms())
	return null


func _give(content: Dictionary) -> Answer:
	return Answer.of(FOUND, JSON.stringify(content))


func _show_base(status: int) -> Answer:
	return _show(status, _base.settled_to(_now_ms()))


func _show(status: int, base: FakeBase) -> Answer:
	return Answer.of(status, JSON.stringify(base.to_view()))


func _refuse_for(missing: FourXMissing) -> Answer:
	var is_nonsense := (
		missing.reason
		in [
			"UNKNOWN_BUILDING",
			"UNKNOWN_UNIT",
			"UNKNOWN_RESEARCH",
			"UNKNOWN_ITEM",
			"BAD_REQUEST",
			"INVALID_TARGET",
		]
	)
	return _refuse(
		BAD_REQUEST if is_nonsense else CONFLICT, missing.reason, "refused for %s" % missing.id
	)


func _refuse(status: int, code: String, message: String) -> Answer:
	return Answer.of(status, JSON.stringify({"error": code, "message": message}))
