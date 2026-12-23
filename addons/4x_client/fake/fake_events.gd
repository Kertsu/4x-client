extends RefCounted
## The timed events of the fake server, the same for everybody, and what a base scores in them, by
## the engine's rules. The engine also pays what was reached when an event closes. This doesn't.

const EventDefinition := preload("../pack/event_definition.gd")
const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const FakeQuests := preload("fake_quests.gd")
const IsoTime := preload("../shared/iso_time.gd")
const OrderRules := preload("../order/order_rules.gd")
const PackSource := preload("../pack/pack_source.gd")
const Uuid := preload("../shared/uuid.gd")

const MS_PER_SECOND := 1000

## By id.
var _templates: Dictionary[String, EventDefinition] = {}
## In the order they begin.
var _runs: Array[Run] = []


## One run of an event.
class Run:
	extends RefCounted
	var id := Uuid.random()
	var template: EventDefinition
	var begins_ms: int
	var ends_ms: int

	func closes_ms() -> int:
		return ends_ms + template.claim_seconds * MS_PER_SECOND

	func state_at(now_ms: int) -> String:
		if now_ms < begins_ms:
			return "upcoming"
		return "active" if now_ms < ends_ms else "ended"


## What can't be read is added to `problems`.
func _init(source: PackSource, problems: Array[String]) -> void:
	for template: EventDefinition in EventDefinition.all_in(source, problems):
		_templates[template.id] = template


## Null for one the pack doesn't have.
func find_template(template_id: String) -> EventDefinition:
	return _templates.get(template_id)


## Lets an event of the pack run, and gives the id of this run.
func add(template: EventDefinition, begins_ms: int, ends_ms: int) -> String:
	var run := Run.new()
	run.template = template
	run.begins_ms = begins_ms
	run.ends_ms = ends_ms

	var later := _runs.find_custom(func(other: Run) -> bool: return other.begins_ms > begins_ms)
	_runs.insert(later if later >= 0 else _runs.size(), run)
	return run.id


## Counts what happened to `base` in every event that was running then. The base already has what
## came of it.
func count(base: FakeBase, fact: Fact) -> void:
	for run: Run in _runs:
		if fact.at_ms < run.begins_ms or fact.at_ms >= run.ends_ms:
			continue
		var worth := _worth(run.template, fact)
		if worth > 0 and _unmet(base, run.template).is_empty():
			base.event_points[run.id] = base.event_points.get(run.id, 0) + worth


## The engine's answer about the events for `base`, with the fields this client reads, and the state
## to hold what the client makes of the times against.
func to_view(base: FakeBase, now_ms: int) -> Dictionary:
	var open := _runs.filter(func(run: Run) -> bool: return now_ms < run.closes_ms())
	return {
		"events": open.map(func(run: Run) -> Dictionary: return _run_to_view(base, run, now_ms))
	}


func _run_to_view(base: FakeBase, run: Run, now_ms: int) -> Dictionary:
	var points: int = base.event_points.get(run.id, 0)
	var unmet := _unmet(base, run.template).map(
		func(missing: FourXMissing) -> Dictionary:
			return FakeQuests.requirement_to_view(missing.any_of)
	)
	return {
		"eventId": run.id,
		"templateId": run.template.id,
		"startsAt": IsoTime.from_unix_ms(run.begins_ms),
		"endsAt": IsoTime.from_unix_ms(run.ends_ms),
		"claimEndsAt": IsoTime.from_unix_ms(run.closes_ms()),
		"state": run.state_at(now_ms),
		"points": points,
		"unmet": unmet,
		"tiers": run.template.tiers.map(_tier_to_view.bind(points)),
	}


func _tier_to_view(tier: EventDefinition.Tier, points: int) -> Dictionary:
	return {
		"points": tier.points,
		"reward": {"resources": tier.reward.resources, "items": tier.reward.items},
		"reached": points >= tier.points,
	}


## Every rule that fits adds up, each rounded down by itself.
func _worth(template: EventDefinition, fact: Fact) -> int:
	var worth := 0
	for score: EventDefinition.Score in template.scores:
		worth += floori(fact.points_by(score.rule) * score.weight)
	return worth


## Without the jobs that are still queued, also those that end at this very moment. On the engine
## they count once they have finished.
func _unmet(base: FakeBase, template: EventDefinition) -> Array[FourXMissing]:
	if template.requires.is_empty():
		return []

	return OrderRules.unmet(base.to_state(), template.requires, FakeQuests.BEFORE_ALL_JOBS_MS)
