extends RefCounted
## The timed events of the fake server, the same for everybody, and what a base scores in them, by
## the engine's rules. What is for an alliance stays out.

const EventDefinition := preload("../pack/event_definition.gd")
const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const FakeJoinRequests := preload("fake_join_requests.gd")
const FakeQuests := preload("fake_quests.gd")
const FakeRanking := preload("fake_ranking.gd")
const IsoTime := preload("../shared/iso_time.gd")
const OrderRules := preload("../order/order_rules.gd")
const PackSource := preload("../pack/pack_source.gd")
const Uuid := preload("../shared/uuid.gd")

const MS_PER_SECOND := 1000

## What the engine takes for the id of an event of a schedule: the id of that, and when it begins.
const SCHEDULED_ID := "(?i)^[\\da-f]{8}(-[\\da-f]{4}){3}-[\\da-f]{12}:\\S+\\z"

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
	var ranking := FakeRanking.new()
	## The template as it was when somebody first had points here. The places win what that says,
	## whatever a newer pack does. Null while nobody had any.
	var ranked_by: EventDefinition

	func save_points(base_id: String, points: int, reached_ms: int) -> void:
		if points > 0 and not ranked_by:
			ranked_by = template
		ranking.save(base_id, points, reached_ms)

	func closes_ms() -> int:
		return ends_ms + template.claim_seconds * MS_PER_SECOND

	func state_at(now_ms: int) -> String:
		if now_ms < begins_ms:
			return "upcoming"
		return "active" if now_ms < ends_ms else "ended"


## Takes the events of a pack. Those that run already go by it from now on. What can't be read is
## added to `problems`.
func read(source: PackSource, problems: Array[String]) -> void:
	_templates.clear()
	for template: EventDefinition in EventDefinition.all_in(source, problems):
		_templates[template.id] = template
	for run: Run in _runs:
		run.template = _templates.get(run.template.id, run.template)


## Whether the engine takes it for the id of an event.
static func is_id(event_id: String) -> bool:
	var is_scheduled := RegEx.create_from_string(SCHEDULED_ID).search(event_id) != null
	return is_scheduled or FakeJoinRequests.is_id(event_id)


## In the order they begin, also those that are over.
func runs() -> Array[Run]:
	return _runs


## Null for one that never ran. Capital letters make no difference, but for the moment in the id of
## an event of a schedule, like on the engine.
func find(event_id: String) -> Run:
	var id := event_id.get_slice(":", 0)
	var known_id := id.to_lower() + event_id.trim_prefix(id)
	for run: Run in _runs:
		if run.id == known_id:
			return run

	return null


## Null for one the pack doesn't have.
func find_template(template_id: String) -> EventDefinition:
	return _templates.get(template_id)


## The first event of the pack, or an empty text.
func first_template_id() -> String:
	return "" if _templates.is_empty() else _templates.values()[0].id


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
			base.event_reached_ms[run.id] = fact.at_ms


## Keeps for the rankings what `base` has scored, now that it is saved.
func save(base: FakeBase) -> void:
	for run: Run in _runs:
		if run.id in base.event_points:
			run.save_points(base.id, base.event_points[run.id], base.event_reached_ms[run.id])


## The events that close up to `now_ms` and that `base` can have something in. `since_ms` is when
## the base was as it is. One without points is here too, because the engine adds the amounts up to
## that moment first, which can show in their last digit.
func closing(base: FakeBase, since_ms: int, now_ms: int) -> Array[Run]:
	return _runs.filter(
		func(run: Run) -> bool:
			return (
				run.closes_ms() <= now_ms
				and run.id not in base.closed_events
				and (run.ends_ms > since_ms or run.id in base.event_points)
			)
	)


## Pays what was reached in `run` and not claimed, as it closes. After that the base only has its
## points, for the ranking.
func close(base: FakeBase, run: Run) -> void:
	var points: int = base.event_points.get(run.id, 0)
	var claimed := _claimed_in(base, run.id)
	base.closed_events.append(run.id)
	base.event_claims.erase(run.id)

	var owed := range(run.template.tiers.size()).filter(
		func(tier: int) -> bool:
			return points >= run.template.tiers[tier].points and tier not in claimed
	)
	if owed.is_empty():
		return

	var payload := {
		"eventId": run.id,
		"templateId": run.template.id,
		"points": points,
		"tiers": owed,
		"allianceId": null,
		"alliancePoints": 0,
		"allianceTiers": [],
		"reward": _give_all(base, run.template, owed),
	}
	base.reports.file("event:%s" % run.id, "event.rewarded", run.closes_ms(), payload)


## The engine's code for why a tier can't be claimed, or an empty text.
func problem(base: FakeBase, event_id: String, tier: int, now_ms: int) -> String:
	if tier < 0 or not is_id(event_id):
		return "BAD_REQUEST"
	var run := find(event_id)
	if not run:
		return "UNKNOWN_EVENT"
	if now_ms < run.begins_ms:
		return "EVENT_NOT_STARTED"
	if now_ms >= run.closes_ms():
		return "EVENT_CLOSED"

	return _problem_with_tier(base, run, tier)


## Gives `base` the reward of a tier, and the engine's answer about what it got.
func claim(base: FakeBase, event_id: String, tier: int) -> Dictionary:
	var run := find(event_id)
	base.event_claims[run.id] = _claimed_in(base, run.id) + [tier]
	return base.give(run.template.tiers[tier].reward)


## The engine's answer about the events for `base`, with the fields this client reads, and the state
## to hold what the client makes of the times against.
func to_view(base: FakeBase, now_ms: int) -> Dictionary:
	var open := _runs.filter(func(run: Run) -> bool: return now_ms < run.closes_ms())
	return {
		"events": open.map(func(run: Run) -> Dictionary: return _run_to_view(base, run, now_ms))
	}


func _run_to_view(base: FakeBase, run: Run, now_ms: int) -> Dictionary:
	var points: int = base.event_points.get(run.id, 0)
	var claimed := _claimed_in(base, run.id)
	var tiers: Array[Dictionary] = []
	for tier: EventDefinition.Tier in run.template.tiers:
		tiers.append(_tier_to_view(tier, points, tiers.size() in claimed))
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
		"tiers": tiers,
	}


func _tier_to_view(tier: EventDefinition.Tier, points: int, is_claimed: bool) -> Dictionary:
	return {
		"points": tier.points,
		"reward": {"resources": tier.reward.resources, "items": tier.reward.items},
		"reached": points >= tier.points,
		"claimed": is_claimed,
	}


func _problem_with_tier(base: FakeBase, run: Run, tier: int) -> String:
	if tier >= run.template.tiers.size():
		return "UNKNOWN_TIER"
	if base.event_points.get(run.id, 0) < run.template.tiers[tier].points:
		return "TIER_NOT_REACHED"

	return "ALREADY_CLAIMED" if tier in _claimed_in(base, run.id) else ""


func _claimed_in(base: FakeBase, event_id: String) -> Array:
	return base.event_claims.get(event_id, [])


## One tier after the other, like the engine, and what all of it came to.
func _give_all(base: FakeBase, template: EventDefinition, tiers: Array) -> Dictionary:
	var resources := {}
	var items := {}
	for tier: int in tiers:
		var given := base.give(template.tiers[tier].reward)
		var given_resources: Dictionary = given.resources
		var given_items: Dictionary = given.items
		_add(resources, given_resources)
		_add(items, given_items)
	return {"resources": resources, "items": items}


func _add(total: Dictionary, given: Dictionary) -> void:
	for id: String in given:
		total[id] = total.get(id, 0) + given[id]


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
