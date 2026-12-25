extends RefCounted
## A base on the fake server, kept by the engine's rules.

const BaseState := preload("../base/base_state.gd")
const BuildingLevel := preload("../pack/building_level.gd")
const Economy := preload("economy.gd")
const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const FakeEvents := preload("fake_events.gd")
const FakeFormations := preload("fake_formations.gd")
const FakeMarch := preload("fake_march.gd")
const FakeNodes := preload("fake_nodes.gd")
const FakeQuests := preload("fake_quests.gd")
const FakeReports := preload("fake_reports.gd")
const FakeSpawns := preload("fake_spawns.gd")
const FakeStore := preload("fake_store.gd")
const FakeStreak := preload("fake_streak.gd")
const FakeVisit := preload("fake_visit.gd")
const GamePeriod := preload("../time/game_period.gd")
const Gathering := preload("../march/gathering.gd")
const Grants := preload("../pack/grants.gd")
const Hospital := preload("hospital.gd")
const IsoTime := preload("../shared/iso_time.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Pack := preload("../pack/pack.gd")
const ResearchLevel := preload("../pack/research_level.gd")
const Uuid := preload("../shared/uuid.gd")

const MS_PER_SECOND := 1000
const SECONDS_PER_HOUR := 3600.0

## The engine rounds the rates it tells to this many parts of one per hour.
const RATE_PRECISION := 1e6

## So many marches that came home stay in the base.
const MOST_HOME := 5

var id := Uuid.random()
## The world whose map it stands on, and the tile there where it starts.
var world_id := ""
var tile := Vector2i.ZERO
## Empty before the player chose one.
var role := ""
var amounts: Dictionary[String, float] = {}
## By building and slot, like in the base view.
var levels: Dictionary[String, PackedInt32Array] = {}
var units: Dictionary[String, int] = {}
## Those in the hospital, without who is being healed.
var wounded: Dictionary[String, int] = {}
var items: Dictionary[String, int] = {}
var research: Dictionary[String, int] = {}
var builds: Array[FourXBuild] = []
var trainings: Array[FourXTraining] = []
## At most one.
var healings: Array[FourXHealing] = []
var researches: Array[FourXResearch] = []
var perks: Array[FourXPerk] = []
## Oldest first.
var marches: Array[FakeMarch] = []
var formations := FakeFormations.new()
var vip_points := 0
## When the daily reward of a VIP level was claimed last. 0 before the first one.
var vip_claimed_ms := 0
## Null before the first daily reward.
var streak: FakeStreak
var quests: FakeQuests
## By the id of the event, for those in which it has scored.
var event_points: Dictionary[String, int] = {}
## When it last scored in each of these.
var event_reached_ms: Dictionary[String, int] = {}
## Those that have closed and paid.
var closed_events: Array[String] = []
## The tiers it has claimed, by the id of the event.
var event_claims: Dictionary[String, Array] = {}
## By offer, for those that were bought.
var purchases: Dictionary[String, FakeStore.Purchases] = {}
var reports := FakeReports.new()
## The rolls in a row that missed what a drop table guarantees, by what counts them.
var drop_misses: Dictionary[String, int] = {}

var _pack: Pack
## The armies and the places to gather from on the map it stands on. Null before it is founded.
var _spawns: FakeSpawns
var _nodes: FakeNodes
## The same for every base of the server.
var _timed_events: FakeEvents
## When everything above was like this.
var _as_of_ms: int


## Something that happens to the base by itself at a set moment.
class Event:
	extends RefCounted
	var at_ms: int
	var happen: Callable

	func _init(happens_ms: int, happening: Callable) -> void:
		at_ms = happens_ms
		happen = happening


## A base with what the pack gives everybody. Its time starts when it is founded.
static func prepared(pack: Pack, events: FakeEvents) -> FakeBase:
	var base := FakeBase.new()
	base._pack = pack
	base._timed_events = events
	base.quests = FakeQuests.new(pack)
	base.add_new(false)
	return base


## Has what the pack has and the base doesn't know yet. A founded one only gets empty slots. It
## doesn't get to know a new resource: on the engine, it makes none of it before it was given some.
func add_new(is_founded: bool) -> void:
	for building_id: String in _pack.buildings:
		var building := _pack.buildings[building_id]
		var is_known := building_id in levels
		var built: PackedInt32Array = levels.get(building_id, PackedInt32Array())
		for slot: int in range(built.size(), building.slots.size()):
			set_level(building_id, slot, 0)
		if not is_founded and not is_known:
			set_level(building_id, 0, building.starting_level)
	if is_founded:
		return

	for resource_id: String in _pack.resources:
		amounts[resource_id] = amounts.get(resource_id, _pack.resources[resource_id].starting)


## This base at its place on the map, with its time starting at `now_ms`. Jobs that were prepared
## and are over by then have ended.
func founded_at(
	now_ms: int, on_world_id: String, at_tile: Vector2i, spawns: FakeSpawns, nodes: FakeNodes
) -> FakeBase:
	var base := _copy()
	base._spawns = spawns
	base._nodes = nodes
	base.world_id = on_world_id
	base.tile = at_tile
	base._as_of_ms = now_ms
	return base.settled_to(now_ms)


## The same base later on: jobs end and marches arrive and come home in the order of their time, and
## everything is produced at the rates in force in between. This one stays as it is.
func settled_to(now_ms: int) -> FakeBase:
	var settled := _copy()
	if _spawns:
		_spawns.settle_to(now_ms)
		_nodes.settle_to(now_ms)

	for event: Event in settled._events_until(now_ms):
		settled._go_on_until(event.at_ms)
		event.happen.call()

	settled._go_on_until(now_ms)
	settled.perks = perks.filter(func(perk: FourXPerk) -> bool: return perk.ends_ms > now_ms)
	return settled


## Whether something can have happened to it before this moment that it doesn't know yet, because a
## job runs or a march is out.
func has_work_before(moment_ms: int) -> bool:
	if _as_of_ms >= moment_ms:
		return false

	return (
		builds.size() + trainings.size() + healings.size() + researches.size() > 0
		or marches.any(func(march: FakeMarch) -> bool: return not march.is_home)
	)


## In the order of their time. Those at the same moment stay in the engine's order.
func _events_until(now_ms: int) -> Array[Event]:
	var events: Array[Event] = []
	var jobs: Array[FourXJob] = []
	jobs.append_array(builds)
	jobs.append_array(trainings)
	jobs.append_array(healings)
	jobs.append_array(researches)
	for job: FourXJob in jobs:
		events.append(Event.new(job.ends_ms, _finish.bind(job)))
	for march: FakeMarch in marches:
		if march.is_gathering(now_ms):
			_nodes.tell(march)
			for defence: FakeVisit.Defence in _nodes.defences_of(march.id):
				events.append(Event.new(defence.at_ms, _file_attack.bind(march, defence)))
			if not march.outcome:
				continue
		if not march.outcome:
			events.append(Event.new(march.arrives_ms, _arrive.bind(march)))
		if not march.is_home:
			events.append(Event.new(march.returns_ms, _bring_home.bind(march)))
	# Last, because what else happens at the same moment comes before it.
	for run: FakeEvents.Run in _timed_events.closing(self, _as_of_ms, now_ms):
		events.append(Event.new(run.closes_ms(), _timed_events.close.bind(self, run)))

	events = events.filter(func(event: Event) -> bool: return event.at_ms <= now_ms)
	var listed := events.duplicate()
	events.sort_custom(
		func(left: Event, right: Event) -> bool:
			if left.at_ms == right.at_ms:
				return listed.find(left) < listed.find(right)
			return left.at_ms < right.at_ms
	)
	return events


func set_level(building_id: String, slot: int, level: int) -> void:
	var current: PackedInt32Array = levels.get(building_id, PackedInt32Array())
	levels[building_id] = BaseState.with_level(current, slot, level)


func pay(cost: Dictionary[String, float], item_cost: Dictionary[String, int], count: int) -> void:
	for resource_id: String in cost:
		amounts[resource_id] = amounts.get(resource_id, 0.0) - cost[resource_id] * count
	for item_id: String in item_cost:
		items[item_id] -= item_cost[item_id] * count


## Adds up to what the stores have room for, and gives what that was. The rest is lost.
func credit(gain: Dictionary[String, float], count: int) -> Dictionary[String, float]:
	var storages := Economy.storages(_pack, levels)
	var added: Dictionary[String, float] = {}
	for resource_id: String in gain:
		var amount: float = amounts.get(resource_id, 0.0)
		var room := maxf(0.0, storages[resource_id] - amount)
		added[resource_id] = minf(gain[resource_id] * count, room)
		amounts[resource_id] = amount + added[resource_id]

	return added


## Takes wounded units into treatment until `ends_ms`. They keep their places in the hospital.
func start_healing(unit_id: String, count: int, ends_ms: int) -> void:
	wounded[unit_id] -= count
	if wounded[unit_id] == 0:
		wounded.erase(unit_id)
	healings.append(FourXHealing.new(Uuid.random(), ends_ms, unit_id, count))


## Lets a running job end sooner, but no earlier than now. If that is now, it has ended.
func speed_up(job_id: String, seconds: int) -> void:
	for job: FourXJob in builds + trainings + healings + researches:
		if job.id == job_id:
			job.ends_ms = maxi(_as_of_ms, job.ends_ms - seconds * MS_PER_SECOND)
			if job.ends_ms == _as_of_ms:
				_finish(job)


## Sends a march on its way, which takes `seconds` each way.
func send(march: FakeMarch, seconds: int) -> void:
	march.started_ms = _as_of_ms
	march.arrives_ms = _as_of_ms + seconds * MS_PER_SECOND
	march.returns_ms = march.arrives_ms + seconds * MS_PER_SECOND
	march.modifiers = _modifiers()
	for unit_id: String in march.army:
		units[unit_id] -= march.army[unit_id]

	var at_home := marches.filter(func(other: FakeMarch) -> bool: return other.is_home)
	for old: FakeMarch in at_home.slice(0, maxi(0, at_home.size() - MOST_HOME + 1)):
		marches.erase(old)
	marches.append(march)
	if march.node:
		march.gathering = Gathering.of(_pack, march.node, march.army, _effects())
		_nodes.expect(march, id)
	else:
		_spawns.expect(march)


## Lets a march turn around that hasn't arrived, or that gathers.
func recall(march: FakeMarch) -> void:
	if march.is_gathering(_as_of_ms):
		_nodes.call_back(march, _as_of_ms)
		return

	march.outcome = FakeMarch.RECALLED
	march.arrives_ms = _as_of_ms
	march.returns_ms = _as_of_ms + (_as_of_ms - march.started_ms)
	_spawns.forget(march.id)
	_nodes.forget(march.id)
	if march.returns_ms == _as_of_ms:
		_bring_home(march)


func find_march(march_id: String) -> FakeMarch:
	for march: FakeMarch in marches:
		if march.id == march_id:
			return march

	return null


## Something happened to the base. Everything that counts such things hears of it here.
func note(fact: Fact) -> void:
	_timed_events.count(self, fact)
	quests.count(self, fact)


func set_event_points(event_id: String, points: int, reached_ms: int) -> void:
	event_points[event_id] = points
	event_reached_ms[event_id] = reached_ms


## Lets a perk work from `starts_ms` on. It takes the place of the one of its group, also of itself.
func start_perk(item_id: String, starts_ms: int, ends_ms: int) -> void:
	var group := _pack.perk_group_of(item_id)
	perks = perks.filter(
		func(perk: FourXPerk) -> bool: return _pack.perk_group_of(perk.item_id) != group
	)
	perks.append(FourXPerk.new(item_id, starts_ms, ends_ms))


## Gives what `reward` promises, as far as the stores have room for it. Items always fit. What it
## gave is in the answer, as the engine writes it.
func give(reward: FourXReward) -> Dictionary:
	var promised: Dictionary[String, float] = {}
	promised.assign(reward.resources)
	for item_id: String in reward.items:
		items[item_id] = items.get(item_id, 0) + reward.items[item_id]

	return {"resources": credit(promised, 1), "items": reward.items}


## The base view the engine would send, with the fields this client reads.
func to_view() -> Dictionary:
	var view := _to_exact_view()
	for resource_id: String in amounts:
		view.resources[resource_id].amount = floorf(amounts[resource_id])

	return view


## The base for the rules of the client, which then decide like the engine: by the exact amounts.
func to_state() -> BaseState:
	return BaseState.of(JsonRecord.of(_to_exact_view(), "", []))


func _to_exact_view() -> Dictionary:
	var storages := Economy.storages(_pack, levels)
	var rates := Economy.rates(_pack, levels, amounts)
	var resources := {}
	for resource_id: String in amounts:
		var per_hour := rates[resource_id] * SECONDS_PER_HOUR
		resources[resource_id] = {
			"amount": amounts[resource_id],
			"cap": null,
			"perHour": floorf(per_hour * RATE_PRECISION + 0.5) / RATE_PRECISION,
		}
		if not is_inf(storages[resource_id]):
			resources[resource_id].cap = storages[resource_id]

	var buildings := {}
	for building_id: String in levels:
		buildings[building_id] = Array(levels[building_id])

	var chosen_role: Variant = null
	if role:
		chosen_role = role

	return {
		"id": id,
		"asOf": IsoTime.from_unix_ms(_as_of_ms),
		# There is one world, so every base is at home.
		"homeWorldId": world_id,
		"mapWorldId": world_id,
		"position": {"x": tile.x, "y": tile.y},
		"size": _pack.map.base_size,
		"role": chosen_role,
		"resources": resources,
		"buildings": buildings,
		"buildQueue": builds.map(_build_to_view),
		"units": units,
		"wounded": wounded,
		"hospitalCapacity": _hospital().capacity,
		"trainingQueue": trainings.map(_training_to_view),
		"healQueue": healings.map(_healing_to_view),
		"items": items,
		"research": research,
		"researchQueue": researches.map(_research_to_view),
		"perks": perks.map(_perk_to_view),
		"queueLimits": _queue_limits(),
		"marches":
		marches.map(func(march: FakeMarch) -> Dictionary: return march.to_view(_as_of_ms)),
		"formations": formations.to_view(march_limit()),
		"marchLimit": march_limit(),
		"marchSize": _most_units_in_a_march(),
	}


func _build_to_view(build: FourXBuild) -> Dictionary:
	return {
		"id": build.id,
		"buildingId": build.building_id,
		"slot": build.slot,
		"targetLevel": build.level,
		"endsAt": IsoTime.from_unix_ms(build.ends_ms),
	}


func _training_to_view(training: FourXTraining) -> Dictionary:
	return {
		"id": training.id,
		"unitId": training.unit_id,
		"count": training.count,
		"endsAt": IsoTime.from_unix_ms(training.ends_ms),
	}


func _healing_to_view(healing: FourXHealing) -> Dictionary:
	return {
		"id": healing.id,
		"unitId": healing.unit_id,
		"count": healing.count,
		"endsAt": IsoTime.from_unix_ms(healing.ends_ms),
	}


func _research_to_view(job: FourXResearch) -> Dictionary:
	return {
		"id": job.id,
		"researchId": job.research_id,
		"targetLevel": job.level,
		"endsAt": IsoTime.from_unix_ms(job.ends_ms),
	}


func _perk_to_view(perk: FourXPerk) -> Dictionary:
	return {
		"itemId": perk.item_id,
		"startedAt": IsoTime.from_unix_ms(perk.started_ms),
		"endsAt": IsoTime.from_unix_ms(perk.ends_ms),
	}


## What everything that the base has lets it do more of.
func _grants() -> Array[Dictionary]:
	var sources: Array[Dictionary] = [_pack.grants]
	for level: BuildingLevel in Economy.built(_pack, levels):
		sources.append(level.gives.grants)
	for level: ResearchLevel in _finished_research():
		sources.append(level.gives.grants)
	if role in _pack.roles:
		sources.append(_pack.roles[role].grants)
	for perk: FourXPerk in perks:
		if perk.item_id in _pack.items:
			sources.append(_pack.items[perk.item_id].grants)
	sources.append_array(vip_grants())

	return sources


## What the VIP level lets it do more of. Empty without VIP.
func vip_grants() -> Array[Dictionary]:
	if _pack.vip.levels.is_empty():
		return []
	return [_pack.vip.levels[vip_level()].gives.grants]


func vip_level() -> int:
	return _pack.vip.level_at(vip_points)


## What everything that the base has adds to its units in a fight.
func _modifiers() -> Array[FourXModifier]:
	var modifiers: Array[FourXModifier] = []
	for level: BuildingLevel in Economy.built(_pack, levels):
		modifiers.append_array(level.gives.modifiers)
	for level: ResearchLevel in _finished_research():
		modifiers.append_array(level.gives.modifiers)
	if role in _pack.roles:
		modifiers.append_array(_pack.roles[role].modifiers)
	if not _pack.vip.levels.is_empty():
		modifiers.append_array(_pack.vip.levels[vip_level()].gives.modifiers)
	for perk: FourXPerk in perks:
		if perk.item_id in _pack.items:
			modifiers.append_array(_pack.items[perk.item_id].modifiers)

	return modifiers


## What everything that the base has changes for it outside of fights. The engine adds up in this
## order.
func _effects() -> Array[FourXEffect]:
	var effects: Array[FourXEffect] = []
	if role in _pack.roles:
		effects.append_array(_pack.roles[role].effects)
	if not _pack.vip.levels.is_empty():
		effects.append_array(_pack.vip.levels[vip_level()].gives.effects)
	for level: BuildingLevel in Economy.built(_pack, levels):
		effects.append_array(level.gives.effects)
	for level: ResearchLevel in _finished_research():
		effects.append_array(level.gives.effects)

	return effects


func _hospital() -> Hospital:
	return Hospital.of(_pack, levels, _effects())


func _queue_limits() -> Dictionary:
	var sources := _grants()
	return {
		"build": Grants.total(sources, Grants.BUILD_QUEUES),
		"training": Grants.total(sources, Grants.TRAINING_QUEUES),
		"research": Grants.total(sources, Grants.RESEARCH_QUEUES),
	}


## How many marches may be out at once.
func march_limit() -> int:
	return Grants.total(_grants(), Grants.MARCHES)


## Null when nothing sets a limit.
func _most_units_in_a_march() -> Variant:
	var sources := _grants().filter(
		func(grants: Dictionary) -> bool: return Grants.MARCH_SIZE in grants
	)
	if sources.is_empty():
		return null
	return Grants.total(sources, Grants.MARCH_SIZE)


## The current level of every research that has one.
func _finished_research() -> Array[ResearchLevel]:
	var found: Array[ResearchLevel] = []
	for research_id: String in _pack.research:
		var current: int = research.get(research_id, 0)
		var level := _pack.research[research_id].find_level(current)
		if level:
			found.append(level)

	return found


func _copy() -> FakeBase:
	var copy := FakeBase.new()
	copy.id = id
	copy.world_id = world_id
	copy.tile = tile
	copy.role = role
	copy.amounts = amounts.duplicate()
	copy.levels = levels.duplicate()
	copy.units = units.duplicate()
	copy.wounded = wounded.duplicate()
	copy.items = items.duplicate()
	copy.research = research.duplicate()
	copy.builds = builds.duplicate()
	copy.trainings = trainings.duplicate()
	copy.healings = healings.duplicate()
	copy.researches = researches.duplicate()
	copy.perks = perks.duplicate()
	for march: FakeMarch in marches:
		copy.marches.append(march.copy())
	copy.formations = formations.copy()
	copy._spawns = _spawns
	copy._nodes = _nodes
	copy.vip_points = vip_points
	copy.vip_claimed_ms = vip_claimed_ms
	copy.streak = streak
	copy.quests = quests.copy()
	copy.event_points = event_points.duplicate()
	copy.event_reached_ms = event_reached_ms.duplicate()
	copy.closed_events = closed_events.duplicate()
	copy.event_claims = event_claims.duplicate()
	copy.purchases = purchases.duplicate()
	copy.reports = reports.copy()
	copy.drop_misses = drop_misses.duplicate()
	copy._pack = _pack
	copy._timed_events = _timed_events
	copy._as_of_ms = _as_of_ms
	return copy


## Produces, and starts the quests over on the way at every new day and week.
func _go_on_until(moment_ms: int) -> void:
	var day_ms := quests.next_reset_ms(GamePeriod.DAILY, _as_of_ms)
	var week_ms := quests.next_reset_ms(GamePeriod.WEEKLY, _as_of_ms)
	while mini(day_ms, week_ms) <= moment_ms:
		var reset_ms := mini(day_ms, week_ms)
		_produce_until(reset_ms)
		if day_ms == reset_ms:
			quests.start_over(self, GamePeriod.DAILY, reset_ms)
			day_ms = quests.next_reset_ms(GamePeriod.DAILY, reset_ms)
		if week_ms == reset_ms:
			quests.start_over(self, GamePeriod.WEEKLY, reset_ms)
			week_ms = quests.next_reset_ms(GamePeriod.WEEKLY, reset_ms)

	_produce_until(moment_ms)


func _produce_until(moment_ms: int) -> void:
	if moment_ms > _as_of_ms:
		amounts = Economy.advanced(_pack, levels, amounts, _as_of_ms, moment_ms)
		_as_of_ms = moment_ms


func _finish(job: FourXJob) -> void:
	if job is FourXBuild:
		var build: FourXBuild = job
		set_level(build.building_id, build.slot, build.level)
		builds.erase(build)
		var details := {"buildingId": build.building_id, "slot": build.slot, "level": build.level}
		note(Fact.new("building.upgraded", job.ends_ms, details))
	elif job is FourXTraining:
		var training: FourXTraining = job
		units[training.unit_id] = units.get(training.unit_id, 0) + training.count
		trainings.erase(training)
		var details := {"unitId": training.unit_id, "count": training.count}
		note(Fact.new("unit.trained", job.ends_ms, details))
	elif job is FourXHealing:
		# The base had them before, so nothing counts them and there is no report.
		var healing: FourXHealing = job
		units[healing.unit_id] = units.get(healing.unit_id, 0) + healing.count
		healings.erase(healing)
	elif job is FourXResearch:
		var finished: FourXResearch = job
		research[finished.research_id] = finished.level
		researches.erase(finished)
		var details := {"researchId": finished.research_id, "level": finished.level}
		note(Fact.new("research.completed", job.ends_ms, details))


## It fights, or finds nobody.
func _arrive(march: FakeMarch) -> void:
	_spawns.tell(march)
	if march.has_won():
		note(Fact.new("spawn.defeated", march.arrives_ms, {"level": march.spawn.level}))


## Somebody came for the node where the march gathers. Every time the base settles this is filed
## again, as long as the march is there, and the inbox keeps the first one.
func _file_attack(march: FakeMarch, defence: FakeVisit.Defence) -> void:
	var lost := {}
	if defence.dropped > 0:
		lost[march.node.resource_id] = defence.dropped
	var report := {
		"marchId": march.id,
		"attackerBaseId": defence.attacker_base_id,
		"nodeId": march.node.id,
		"result": defence.fight.to_view(),
		"lost": lost,
		"profiles": {defence.attacker_base_id: defence.attacker_profile},
	}
	reports.file(defence.attacker_march_id, "march.attacked", defence.at_ms, report)


func _bring_home(march: FakeMarch) -> void:
	march.is_home = true
	var survivors := march.survivors()
	for unit_id: String in survivors:
		if survivors[unit_id] > 0:
			units[unit_id] = units.get(unit_id, 0) + survivors[unit_id]

	# With the hospital of this moment, not of the fight.
	var admitted := _take_in(march.losses())
	var added: Dictionary[String, float] = {}
	var won: Dictionary[String, int] = {}
	if march.has_won():
		var hostile := _pack.find_army_at(march.spawn.id)
		added = credit(hostile.exact_amounts, 1)
		won = hostile.reward.items
		for item_id: String in won:
			items[item_id] = items.get(item_id, 0) + won[item_id]
	elif march.gathered > 0:
		added = credit(march.haul(), 1)

	var kind := "march.%s" % march.outcome
	reports.file(march.id, kind, march.returns_ms, march.to_report(added, won, admitted))
	# All that it brought, also what the stores had no room for.
	if march.gathered > 0:
		var details := {
			"resourceId": march.node.resource_id,
			"amount": march.gathered,
			"nodeLevel": march.node.level,
		}
		note(Fact.new("resource.gathered", march.returns_ms, details))


## Gives those of `losses` who are only wounded.
func _take_in(losses: Dictionary[String, int]) -> Dictionary[String, int]:
	var taken := 0
	for unit_id: String in wounded:
		taken += wounded[unit_id]
	for healing: FourXHealing in healings:
		taken += healing.count

	var admitted := _hospital().admit(losses, taken)
	for unit_id: String in admitted:
		wounded[unit_id] = wounded.get(unit_id, 0) + admitted[unit_id]
	return admitted
