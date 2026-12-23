extends "../part/part_state.gd"
## All quests as one answer of the server describes them. It has everything about them, so what the
## game's own pack says doesn't matter here, and the two can differ after an update.

const JsonRecord := preload("../shared/json_record.gd")
const QuestBoard := preload("quest_board.gd")
const Requirement := preload("../pack/requirement.gd")

## A server whose clock is a little behind can still show a day that is over. It is asked again
## after this time.
const BEHIND_MS := 5_000

## In the order of the server's pack.
var quests: Array[FourXQuest] = []


## `at_ms` is when the server said so. It holds until the first quest starts over.
static func of(answer: JsonRecord, at_ms: int) -> QuestBoard:
	var board := QuestBoard.new()
	var done: Array[String] = []
	for entry: JsonRecord in answer.records("quests"):
		var quest := _quest_of(entry)
		board.quests.append(quest)
		board.old_from_ms = mini(board.old_from_ms, quest.resets_ms)
		if quest.steps.all(func(step: FourXQuestStep) -> bool: return step.is_claimed):
			done.append(quest.id)

	for quest: FourXQuest in board.quests:
		if quest.waits_for in done:
			quest.waits_for = ""
	if board.old_from_ms <= at_ms:
		board.old_from_ms = at_ms + BEHIND_MS
	return board


## How many rewards can be claimed.
func waiting() -> int:
	var count := 0
	for quest: FourXQuest in quests:
		count += (
			quest.steps.filter(func(step: FourXQuestStep) -> bool: return step.is_waiting).size()
		)
	return count


static func _quest_of(entry: JsonRecord) -> FourXQuest:
	var quest := FourXQuest.new()
	quest.id = entry.text("questId")
	quest.reset = entry.text("reset")
	quest.resets_ms = entry.moment_ms("resetsAt") if entry.has("resetsAt") else NEVER_MS
	quest.is_locked = entry.flag("locked")
	quest.missing = _missing_of(entry.records("unmet"))
	quest.waits_for = entry.text("after", "") if quest.is_locked else ""
	for step: JsonRecord in entry.records("steps"):
		quest.steps.append(_step_of(step, quest.steps.size(), quest.is_locked))
	return quest


static func _step_of(entry: JsonRecord, index: int, is_locked: bool) -> FourXQuestStep:
	var step := FourXQuestStep.new()
	step.index = index
	if entry.has("reach"):
		step.missing = _missing_of(entry.records("unmet"))
		step.goal = entry.list("reach").size()
		step.progress = step.goal - step.missing.size()
	else:
		step.goal = entry.whole_number("target")
		step.progress = entry.whole_number("points")
	step.reward = FourXReward.of(entry.record("reward"))
	step.is_reached = entry.flag("reached")
	step.is_claimed = entry.flag("claimed")
	step.is_waiting = step.is_reached and not step.is_claimed and not is_locked
	return step


static func _missing_of(unmet: Array[JsonRecord]) -> Array[FourXMissing]:
	var missing: Array[FourXMissing] = []
	for requirement: Requirement in Requirement.all_of(unmet):
		var entry := FourXMissing.new("PREREQUISITE_NOT_MET")
		entry.any_of = requirement.any_of
		missing.append(entry)
	return missing
