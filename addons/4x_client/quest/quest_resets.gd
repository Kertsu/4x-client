extends RefCounted
## When quests start over. What was reached and not claimed by then, the server pays by itself.

const GamePeriod := preload("../time/game_period.gd")
const Pack := preload("../pack/pack.gd")
const QuestDefinition := preload("../pack/quest_definition.gd")


## The first moment after `after_ms` at which a quest of the pack starts over. Far away when none
## does.
static func next_ms(after_ms: int, pack: Pack) -> int:
	var next := GamePeriod.NEVER_MS
	for quest: QuestDefinition in pack.quests.values():
		var ends_ms := GamePeriod.end_ms(
			quest.reset, after_ms, pack.day_starts_at_hour, pack.week_starts_on
		)
		next = mini(next, ends_ms)

	return next
