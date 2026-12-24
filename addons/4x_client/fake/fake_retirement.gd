extends RefCounted
## When the fake server took its quests out, by the engine's rules: at the moment from which it
## plays with the first pack that says so. One that is back in a pack in between begins anew.

const Pack := preload("../pack/pack.gd")
const QuestDefinition := preload("../pack/quest_definition.gd")


## Notes it in `newer`, which the server plays with from `now_ms` on. `before` is the pack until
## then, or null for a server that starts.
static func note(newer: Pack, before: Pack, now_ms: int) -> void:
	for quest: QuestDefinition in newer.quests.values():
		if not newer.is_retired(Pack.QUESTS, quest.id):
			continue
		quest.retired_ms = now_ms
		if before and before.is_retired(Pack.QUESTS, quest.id):
			quest.retired_ms = before.quests[quest.id].retired_ms
