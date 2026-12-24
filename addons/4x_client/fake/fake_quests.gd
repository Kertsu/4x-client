extends RefCounted
## What a base on the fake server has done for its quests, and what it gets for it, by the engine's
## rules.

const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const FakeQuests := preload("fake_quests.gd")
const GamePeriod := preload("../time/game_period.gd")
const IsoTime := preload("../shared/iso_time.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
const QuestDefinition := preload("../pack/quest_definition.gd")
const QuestStep := preload("../pack/quest_step.gd")
const Requirement := preload("../pack/requirement.gd")

const BEFORE_ALL_JOBS_MS := 0

var _pack: Pack
var _progress: Array[Progress] = []


## What counts for a quest until it starts over.
class Progress:
	extends RefCounted
	var quest_id: String
	## When it starts over. No two of a quest do so at the same moment.
	var ends_ms: int
	## By step.
	var points: Dictionary[int, int] = {}
	var claimed: Array[int] = []

	func copy() -> Progress:
		var made := Progress.new()
		made.quest_id = quest_id
		made.ends_ms = ends_ms
		made.points = points.duplicate()
		made.claimed = claimed.duplicate()
		return made


func _init(pack: Pack) -> void:
	_pack = pack


func copy() -> FakeQuests:
	var made := FakeQuests.new(_pack)
	for progress: Progress in _progress:
		made._progress.append(progress.copy())
	return made


## The first moment after `after_ms` at which quests of this kind start over. Far away when the pack
## has none.
func next_reset_ms(reset: String, after_ms: int) -> int:
	var has_some := _pack.quests.values().any(
		func(quest: QuestDefinition) -> bool: return quest.reset == reset
	)
	return _end_ms(reset, after_ms) if has_some else GamePeriod.NEVER_MS


## Counts what happened to `base` for every step it is worth something to. The base already has
## what came of it.
func count(base: FakeBase, fact: Fact) -> void:
	for quest: QuestDefinition in _pack.quests.values():
		var points: Dictionary[int, int] = {}
		for index: int in quest.steps.size():
			var rule := quest.steps[index].rule
			var worth := fact.points_by(rule) if rule else 0
			if worth > 0:
				points[index] = worth
		var is_running := quest.begins_ms <= fact.at_ms and fact.at_ms < quest.retired_ms
		if points.is_empty() or not is_running or _is_locked(base, quest, fact.at_ms):
			continue

		var progress := _progress_at(quest, fact.at_ms)
		for index: int in points:
			progress.points[index] = progress.points.get(index, 0) + points[index]


## Pays what was reached and not claimed in the quests that start over at `ends_ms`. What `base`
## finishes at that same moment comes after it.
func start_over(base: FakeBase, reset: String, ends_ms: int) -> void:
	for quest: QuestDefinition in _pack.quests.values():
		if quest.reset != reset or quest.begins_ms >= ends_ms:
			continue
		var progress := _progress_at(quest, ends_ms - 1)
		var owed: Array[int] = []
		for index: int in quest.steps.size():
			if index not in progress.claimed and _is_reached(base, quest, index, ends_ms - 1):
				owed.append(index)
		if not owed.is_empty():
			_pay(base, quest, owed, ends_ms)
		_progress.erase(progress)


## Gives `base` the rewards of all these steps at once, and files the report about it.
func _pay(base: FakeBase, quest: QuestDefinition, steps: Array[int], ends_ms: int) -> void:
	var total := FourXReward.new()
	for index: int in steps:
		var reward := quest.steps[index].reward
		for resource_id: String in reward.resources:
			var so_far: int = total.resources.get(resource_id, 0)
			total.resources[resource_id] = so_far + reward.resources[resource_id]
		for item_id: String in reward.items:
			total.items[item_id] = total.items.get(item_id, 0) + reward.items[item_id]

	var began_at := IsoTime.from_unix_ms(GamePeriod.start_ms(quest.reset, ends_ms))
	var payload := {
		"questId": quest.id,
		"periodStart": began_at,
		"steps": steps,
		"reward": base.give(total),
	}
	base.reports.file("quest:%s:%s" % [quest.id, began_at], "quest.rewarded", ends_ms, payload)


## The engine's code for why a step can't be claimed, or an empty text.
func problem(base: FakeBase, quest_id: String, step: int, now_ms: int) -> String:
	if step < 0:
		return "BAD_REQUEST"
	if quest_id not in _pack.quests:
		return "UNKNOWN_QUEST"

	var quest := _pack.quests[quest_id]
	if now_ms < quest.begins_ms:
		return "QUEST_UNAVAILABLE"
	return _problem_with(base, quest, step, now_ms)


func _problem_with(base: FakeBase, quest: QuestDefinition, step: int, now_ms: int) -> String:
	if step >= quest.steps.size():
		return "UNKNOWN_STEP"
	if _is_locked(base, quest, now_ms):
		return "QUEST_LOCKED"
	if step in _progress_at(quest, now_ms).claimed:
		return "ALREADY_CLAIMED"

	return "" if _is_reached(base, quest, step, now_ms) else "STEP_NOT_REACHED"


## Gives `base` the reward of a step, and the engine's answer about what it got.
func claim(base: FakeBase, quest_id: String, step: int, now_ms: int) -> Dictionary:
	var definition := _pack.quests[quest_id].steps[step]
	_progress_at(_pack.quests[quest_id], now_ms).claimed.append(step)
	var credited := base.give(definition.reward)

	var details := {"questId": quest_id, "step": step, "activity": definition.activity}
	base.note(Fact.new("quest.claimed", now_ms, details))
	return credited


func set_points(quest_id: String, step: int, points: int, now_ms: int) -> void:
	_progress_at(_pack.quests[quest_id], now_ms).points[step] = points


## The engine's answer about the quests of `base`, with the fields this client reads.
func to_view(base: FakeBase, now_ms: int) -> Dictionary:
	var views := []
	for quest: QuestDefinition in _pack.quests.values():
		if _is_listed(base, quest, now_ms):
			views.append(_quest_to_view(base, quest, now_ms))
	return {"quests": views}


## One that was taken out is there as long as something of it can be claimed.
func _is_listed(base: FakeBase, quest: QuestDefinition, now_ms: int) -> bool:
	if now_ms < quest.begins_ms:
		return false
	if quest.retired_ms == QuestDefinition.NEVER_MS:
		return true

	var claimed := _progress_at(quest, now_ms).claimed
	return range(quest.steps.size()).any(
		func(index: int) -> bool:
			return index not in claimed and _is_reached(base, quest, index, now_ms)
	)


func _quest_to_view(base: FakeBase, quest: QuestDefinition, now_ms: int) -> Dictionary:
	var view := {
		"questId": quest.id,
		"reset": quest.reset,
		"resetsAt": null,
		"locked": _is_locked(base, quest, now_ms),
		"unmet": _unmet_to_view(base, quest.requires),
		"steps":
		range(quest.steps.size()).map(
			func(index: int) -> Dictionary: return _step_to_view(base, quest, index, now_ms)
		),
	}
	var ends_ms := _end_ms(quest.reset, now_ms)
	if ends_ms != GamePeriod.NEVER_MS:
		view.resetsAt = IsoTime.from_unix_ms(ends_ms)
	if quest.after:
		view["after"] = quest.after
	return view


func _step_to_view(base: FakeBase, quest: QuestDefinition, index: int, now_ms: int) -> Dictionary:
	var step := quest.steps[index]
	var progress := _progress_at(quest, now_ms)
	var view := {
		"reward": {"resources": step.reward.resources, "items": step.reward.items},
		"reached": _is_reached(base, quest, index, now_ms),
		"claimed": index in progress.claimed,
	}
	if step.rule:
		view["target"] = step.target
		view["points"] = progress.points.get(index, 0)
	else:
		view["reach"] = step.reach.map(
			func(requirement: Requirement) -> Dictionary:
				return requirement_to_view(requirement.any_of)
		)
		view["unmet"] = _unmet_to_view(base, step.reach)
	return view


## A step that asks for levels goes by those the base has now.
func _is_reached(base: FakeBase, quest: QuestDefinition, index: int, at_ms: int) -> bool:
	var step := quest.steps[index]
	if step.rule:
		return _progress_at(quest, at_ms).points.get(index, 0) >= step.target

	return (
		_counts_levels(quest)
		and not _is_locked(base, quest, at_ms)
		and _unmet(base, step.reach).is_empty()
	)


## Nobody knows when a level was reached. So one that was taken out goes by those of now if it can
## pay only once, and only if it had started before.
func _counts_levels(quest: QuestDefinition) -> bool:
	if quest.retired_ms == QuestDefinition.NEVER_MS:
		return true

	return quest.reset == QuestDefinition.NEVER and quest.begins_ms < quest.retired_ms


func _is_locked(base: FakeBase, quest: QuestDefinition, at_ms: int) -> bool:
	if not _unmet(base, quest.requires).is_empty():
		return true
	if not quest.after:
		return false

	var before := _pack.quests[quest.after]
	return _progress_at(before, at_ms).claimed.size() < before.steps.size()


## Without the jobs that are still queued, also those that end at this very moment. On the engine
## they count once they have finished.
func _unmet(base: FakeBase, asked: Array[Requirement]) -> Array[FourXMissing]:
	if asked.is_empty():
		return []

	return OrderRules.unmet(base.to_state(), asked, BEFORE_ALL_JOBS_MS)


func _unmet_to_view(base: FakeBase, asked: Array[Requirement]) -> Array:
	return _unmet(base, asked).map(
		func(missing: FourXMissing) -> Dictionary: return requirement_to_view(missing.any_of)
	)


## As the engine writes a requirement that any of these meets.
static func requirement_to_view(any_of: Array[FourXLevelRequirement]) -> Dictionary:
	var options := any_of.map(
		func(option: FourXLevelRequirement) -> Dictionary:
			var view := {"%sId" % option.kind: option.id, "level": option.level}
			return view.merged({"count": option.count}) if option.count > 1 else view
	)
	if options.size() > 1:
		return {"anyOf": options}

	return options[0]


## What counts at `at_ms`, from nothing on when it is the first to count.
func _progress_at(quest: QuestDefinition, at_ms: int) -> Progress:
	var ends_ms := _end_ms(quest.reset, at_ms)
	for progress: Progress in _progress:
		if progress.quest_id == quest.id and progress.ends_ms == ends_ms:
			return progress

	var started := Progress.new()
	started.quest_id = quest.id
	started.ends_ms = ends_ms
	_progress.append(started)
	return started


func _end_ms(reset: String, at_ms: int) -> int:
	return GamePeriod.end_ms(reset, at_ms, _pack.day_starts_at_hour, _pack.week_starts_on)
