extends RefCounted
## The base as one answer of the server describes it, and what follows from that by the clock.
##
## It never changes: a newer answer makes a new one. What depends on time is worked out for the
## moment you ask about, on the server's clock. Jobs that have ended by then count as done.

const BaseState := preload("base_state.gd")
const Formation := preload("formation.gd")
const JsonRecord := preload("../shared/json_record.gd")

const MS_PER_HOUR := 3_600_000.0

## Amounts arrive rounded down, so a resource can hold up to this much more than it says.
const ROUNDED_OFF := 1.0

## For a base in which nothing is going to change.
const NEVER_MS := 9_223_372_036_854_775_807

## For marches that may have any number of units.
const NO_LIMIT := -1

var id: String
## When it was like this.
var as_of_ms: int
## The world it belongs to, for good. That one ranks it in events, wherever it stands.
var home_world_id: String
## The world whose map it stands on, and the tiles it stands on there.
var map_world_id: String
var place: Rect2i
## Empty before the player chose one.
var role: String
## Jobs that may run at once with the perks of that moment. Training counts per building.
var build_queues: int
var training_queues: int
var research_queues: int
## Marches that may be out at once, and those that are, also of kinds that the client can't send.
## The engine counts reinforcements among them, for as long as they aren't home again.
var march_limit: int
var marches_out: int
## The most units that one march may have, or `NO_LIMIT`.
var march_size: int
## The most wounded units that the hospital holds. 0 without one.
var hospital_capacity: int
## How many prizes the player could claim at the moment of the answer.
var unclaimed_prizes: int

var _amounts: Dictionary[String, float] = {}
## `INF` for a resource without a limit.
var _storages: Dictionary[String, float] = {}
var _per_hour: Dictionary[String, float] = {}
## What the base still has to pay back.
var _debt: Dictionary[String, float] = {}
## A level for every slot of a building, 0 for an empty one.
var _levels: Dictionary[String, PackedInt32Array] = {}
var _units: Dictionary[String, int] = {}
var _wounded: Dictionary[String, int] = {}
var _items: Dictionary[String, int] = {}
var _research: Dictionary[String, int] = {}
## Oldest first.
var _builds: Array[FourXBuild] = []
var _trainings: Array[FourXTraining] = []
var _healings: Array[FourXHealing] = []
var _researches: Array[FourXResearch] = []
var _perks: Array[FourXPerk] = []
var _marches: Array[FourXMarch] = []
var _formations: Array[Formation] = []
## The ids of the units on every march that isn't home, also of kinds that the client can't send. As
## on the engine, those that help an ally don't count.
var _units_on_marches: Dictionary[String, bool] = {}


## Reads a base view, the engine's answer to everything about a base.
static func of(view: JsonRecord) -> BaseState:
	var state := BaseState.new()
	state.id = view.text("id")
	state.as_of_ms = view.moment_ms("asOf")
	state.home_world_id = view.text("homeWorldId")
	state.map_world_id = view.text("mapWorldId")
	var position := view.record("position")
	var size := view.whole_number("size")
	state.place = Rect2i(position.whole_number("x"), position.whole_number("y"), size, size)
	state.role = view.text("role", "")

	var limits := view.record("queueLimits")
	state.build_queues = limits.whole_number("build")
	state.training_queues = limits.whole_number("training")
	state.research_queues = limits.whole_number("research", 0)

	var resources := view.record("resources")
	for resource_id: String in resources.names():
		var resource := resources.record(resource_id)
		state._amounts[resource_id] = resource.number("amount")
		state._storages[resource_id] = resource.number("cap", INF)
		state._per_hour[resource_id] = resource.number("perHour")
	state._debt = view.numbers("debt", {})

	var buildings := view.record("buildings")
	for building_id: String in buildings.names():
		state._levels[building_id] = PackedInt32Array(buildings.list(building_id))

	state._units = view.whole_numbers("units")
	state._wounded = view.whole_numbers("wounded")
	state.hospital_capacity = view.whole_number("hospitalCapacity")
	state.unclaimed_prizes = view.whole_number("unclaimedPrizes", 0)
	state._items = view.whole_numbers("items")
	state._research = view.whole_numbers("research", {})

	for job: JsonRecord in view.records("buildQueue"):
		state._builds.append(
			FourXBuild.new(
				job.text("id"),
				job.moment_ms("endsAt"),
				job.text("buildingId"),
				job.whole_number("slot"),
				job.whole_number("targetLevel")
			)
		)
	for job: JsonRecord in view.records("trainingQueue"):
		state._trainings.append(
			FourXTraining.new(
				job.text("id"),
				job.moment_ms("endsAt"),
				job.text("unitId"),
				job.whole_number("count")
			)
		)
	for job: JsonRecord in view.records("healQueue"):
		state._healings.append(
			FourXHealing.new(
				job.text("id"),
				job.moment_ms("endsAt"),
				job.text("unitId"),
				job.whole_number("count")
			)
		)
	for job: JsonRecord in view.records("researchQueue", []):
		state._researches.append(
			FourXResearch.new(
				job.text("id"),
				job.moment_ms("endsAt"),
				job.text("researchId"),
				job.whole_number("targetLevel")
			)
		)
	for perk: JsonRecord in view.records("perks", []):
		state._perks.append(
			FourXPerk.new(
				perk.text("itemId"), perk.moment_ms("startedAt"), perk.moment_ms("endsAt")
			)
		)

	# Units that help an ally take up the place of a march, too.
	state.marches_out = view.list("reinforcing", []).size()
	state.march_limit = view.whole_number("marchLimit")
	state.march_size = view.whole_number("marchSize", NO_LIMIT)
	for march: JsonRecord in view.records("marches"):
		if march.text("phase") != FourXMarch.HOME:
			state.marches_out += 1
			for unit_id: String in march.record("army").names():
				state._units_on_marches[unit_id] = true
		var is_known := march.has("spawnId") or march.has("nodeId")
		if is_known and not march.has("rallyId"):
			state._marches.append(FourXMarch.of(march))
	for formation: JsonRecord in view.records("formations"):
		state._formations.append(Formation.of(formation))

	return state


## Every job in the answer, also one that has ended since.
func jobs() -> Array[FourXJob]:
	var all: Array[FourXJob] = []
	all.append_array(_builds)
	all.append_array(_trainings)
	all.append_array(_healings)
	all.append_array(_researches)
	return all


## Every perk in the answer, also one that has ended since.
func perks() -> Array[FourXPerk]:
	return _perks.duplicate()


## Everything in the answer that ends at a set moment, also what has ended since.
func timed() -> Array[FourXTimed]:
	var all: Array[FourXTimed] = []
	all.append_array(jobs())
	all.append_array(_perks)
	return all


## The job with this id, also when it has ended since. Null when the answer doesn't have it.
func find_job(job_id: String) -> FourXJob:
	for job: FourXJob in jobs():
		if job.id == job_id:
			return job

	return null


## The same job or perk as this answer has it, or null. A perk that was used again is still the same
## one here.
func find_current(earlier: FourXTimed) -> FourXTimed:
	if earlier is FourXJob:
		var job: FourXJob = earlier
		return find_job(job.id)

	var used: FourXPerk = earlier
	for perk: FourXPerk in _perks:
		if perk.item_id == used.item_id:
			return perk

	return null


## Every march to a hostile army or a node in the answer, oldest first. Those that are home are
## there for a while.
func marches() -> Array[FourXMarch]:
	return _marches


## The march with this id, or null when the answer doesn't have it.
func find_march(march_id: String) -> FourXMarch:
	for march: FourXMarch in _marches:
		if march.id == march_id:
			return march

	return null


## Whether a march gathers at `now_ms`, as far as the answer says. Until it leaves its node,
## somebody can come and drive it off.
func is_gathering_at(now_ms: int) -> bool:
	return _marches.any(
		func(march: FourXMarch) -> bool:
			return march.phase == FourXMarch.GATHERING and march.leaves_ms > now_ms
	)


## One for every march that might be sent at the moment of the answer. Only to be read.
func formations() -> Array[Formation]:
	return _formations


func builds_at(now_ms: int) -> Array[FourXBuild]:
	return _builds.filter(func(build: FourXBuild) -> bool: return build.ends_ms > now_ms)


func trainings_at(now_ms: int) -> Array[FourXTraining]:
	return _trainings.filter(
		func(training: FourXTraining) -> bool: return training.ends_ms > now_ms
	)


## The engine never has more than one.
func healings_at(now_ms: int) -> Array[FourXHealing]:
	return _healings.filter(func(healing: FourXHealing) -> bool: return healing.ends_ms > now_ms)


func researches_at(now_ms: int) -> Array[FourXResearch]:
	return _researches.filter(func(job: FourXResearch) -> bool: return job.ends_ms > now_ms)


func perks_at(now_ms: int) -> Array[FourXPerk]:
	return _perks.filter(func(perk: FourXPerk) -> bool: return perk.ends_ms > now_ms)


## Goes up to the storage limit and down to zero. What was above the limit already, stays.
func amount_at(resource_id: String, now_ms: int) -> float:
	var amount: float = _amounts.get(resource_id, 0.0)
	var change := rate_of(resource_id) * (now_ms - as_of_ms) / MS_PER_HOUR
	if change > 0.0:
		return maxf(amount, minf(amount + change, storage_of(resource_id)))

	return maxf(0.0, amount + change)


## How much of a resource the base could get at `now_ms` and lose nothing. That first pays what the
## base owes and then fills the store. What comes in by itself does the same, so it takes away from
## both.
func room_for(resource_id: String, now_ms: int) -> float:
	var amount: float = _amounts.get(resource_id, 0.0)
	var change := rate_of(resource_id) * (now_ms - as_of_ms) / MS_PER_HOUR
	var kept := maxf(0.0, amount + minf(0.0, change))
	var room := maxf(0.0, storage_of(resource_id) - kept)
	var owed: float = _debt.get(resource_id, 0.0)

	return maxf(0.0, owed + room - maxf(0.0, change))


## Whether the answer lists it. It leaves out a resource that is new in the pack until the base gets
## some of it.
func has_resource(resource_id: String) -> bool:
	return resource_id in _amounts


func storage_of(resource_id: String) -> float:
	return _storages.get(resource_id, 0.0)


## Per hour, below zero when the buildings use more than they make.
func rate_of(resource_id: String) -> float:
	return _per_hour.get(resource_id, 0.0)


func level_at(building_id: String, slot: int, now_ms: int) -> int:
	var levels := levels_at(building_id, now_ms)
	return levels[slot] if slot >= 0 and slot < levels.size() else 0


## The level of every slot of a building, 0 for an empty one. It can have more slots than the pack,
## when that had more of them once.
func levels_at(building_id: String, now_ms: int) -> PackedInt32Array:
	var levels: PackedInt32Array = _levels.get(building_id, PackedInt32Array())
	for build: FourXBuild in _builds:
		if build.building_id == building_id and build.ends_ms <= now_ms:
			levels = with_level(levels, build.slot, build.level)

	return levels


## A copy of `levels` with `slot` at `level`. Slots that are missing before it are empty.
static func with_level(levels: PackedInt32Array, slot: int, level: int) -> PackedInt32Array:
	var changed := levels.duplicate()
	while changed.size() <= slot:
		changed.append(0)
	changed[slot] = level
	return changed


func units_at(unit_id: String, now_ms: int) -> int:
	var count: int = _units.get(unit_id, 0)
	for training: FourXTraining in _trainings:
		if training.unit_id == unit_id and training.ends_ms <= now_ms:
			count += training.count
	for healing: FourXHealing in _healings:
		if healing.unit_id == unit_id and healing.ends_ms <= now_ms:
			count += healing.count

	return count


## Without those that are being healed.
func wounded_of(unit_id: String) -> int:
	return _wounded.get(unit_id, 0)


func items_of(item_id: String) -> int:
	return _items.get(item_id, 0)


func research_level_at(research_id: String, now_ms: int) -> int:
	var level: int = _research.get(research_id, 0)
	for job: FourXResearch in _researches:
		if job.research_id == research_id and job.ends_ms <= now_ms:
			level = job.level

	return level


## Whether something was taken back from the base that it didn't have any more.
func owes(resource_id: String) -> bool:
	return _debt.get(resource_id, 0.0) > 0.0


func is_on_a_march(unit_id: String) -> bool:
	return unit_id in _units_on_marches


## The first moment after `now_ms` at which a job ends, or `NEVER_MS`.
func next_job_end_after(now_ms: int) -> int:
	var next_ms := NEVER_MS
	for job: FourXJob in jobs():
		if job.ends_ms > now_ms:
			next_ms = mini(next_ms, job.ends_ms)

	return next_ms


## The first moment after `now_ms` at which a job or a perk ends, or `NEVER_MS`.
func next_end_after(now_ms: int) -> int:
	var next_ms := next_job_end_after(now_ms)
	for perk: FourXPerk in _perks:
		if perk.ends_ms > now_ms:
			next_ms = mini(next_ms, perk.ends_ms)

	return next_ms


## The first moment after `now_ms` at which a march arrives, leaves its node or comes home, or
## `NEVER_MS`. What the answer has already isn't ahead, also when it happened at this very moment.
## When one comes home that hasn't left its node yet, isn't known.
func next_move_after(now_ms: int) -> int:
	var next_ms := NEVER_MS
	for march: FourXMarch in _marches:
		if march.phase == FourXMarch.OUTBOUND and march.arrives_ms > now_ms:
			next_ms = mini(next_ms, march.arrives_ms)
		if march.phase == FourXMarch.GATHERING and march.leaves_ms > now_ms:
			next_ms = mini(next_ms, march.leaves_ms)
		var is_return_known := not march.node_id or march.phase == FourXMarch.RETURNING
		if is_return_known and march.phase != FourXMarch.HOME and march.returns_ms > now_ms:
			next_ms = mini(next_ms, march.returns_ms)

	return next_ms


## When some resource is sure to have filled up or run out, or `NEVER_MS`. A full store stops the
## buildings that fill it and an empty one those that use it, so from then on the rates of other
## resources can be different too.
func next_limit_ms() -> int:
	var next_ms := NEVER_MS
	for resource_id: String in _amounts:
		next_ms = mini(next_ms, _limit_of(resource_id))

	return next_ms


func _limit_of(resource_id: String) -> int:
	var amount := _amounts[resource_id]
	var rate := rate_of(resource_id)
	var storage := storage_of(resource_id)
	# A full store with room for 100.5 arrives as 100 too.
	var room := storage - amount if amount < floorf(storage) else 0.0

	var hours := INF
	if rate > 0.0 and room > 0.0:
		hours = room / rate
	elif rate < 0.0:
		hours = (amount + ROUNDED_OFF) / -rate

	return NEVER_MS if is_inf(hours) else as_of_ms + ceili(hours * MS_PER_HOUR)
