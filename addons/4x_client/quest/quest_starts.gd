extends RefCounted
## When quests start that the server hasn't listed yet. It tells nobody, but the pack has the
## moment.

const Pack := preload("../pack/pack.gd")
const QuestBoard := preload("quest_board.gd")
const QuestDefinition := preload("../pack/quest_definition.gd")

## A server whose clock is a little behind can answer without a quest that has started. So the
## quests are read this long after the start, for as long as it is missing, and then no more: a
## server with another pack may never have it.
const LOOKS_AFTER_MS: Array[int] = [0, 5_000, 60_000]


## The first moment from which `board` may lack a quest that has started. The server gave it at
## `read_ms`. Far away when it has them all, or when that was after the last look.
static func next_look_ms(board: QuestBoard, read_ms: int, pack: Pack) -> int:
	var next_ms := QuestBoard.NEVER_MS
	var listed := board.quests.map(func(quest: FourXQuest) -> String: return quest.id)
	for quest: QuestDefinition in pack.quests.values():
		if quest.id in listed or pack.is_retired(Pack.QUESTS, quest.id):
			continue
		for after_ms: int in LOOKS_AFTER_MS:
			if quest.begins_ms + after_ms > read_ms:
				next_ms = mini(next_ms, quest.begins_ms + after_ms)
	return next_ms
