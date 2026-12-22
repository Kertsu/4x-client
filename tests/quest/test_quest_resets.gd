extends GutTest

const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const QuestResets := preload("res://addons/4x_client/quest/quest_resets.gd")


## 2026-03-01 is a Sunday.
func test_the_first_quest_to_start_over_counts() -> void:
	var now := "2026-03-03T12:00:00.000Z"

	assert_eq(_next(now, ["none", "weekly", "daily"]), "2026-03-04T04:00:00.000Z")
	assert_eq(_next(now, ["weekly", "none"]), "2026-03-06T04:00:00.000Z")
	assert_eq(_next("2026-03-04T04:00:00.000Z", ["daily"]), "2026-03-05T04:00:00.000Z")


func test_nothing_starts_over_without_such_quests() -> void:
	assert_eq(QuestResets.next_ms(0, _pack(["none"])), QuestResets.GamePeriod.NEVER_MS)
	assert_eq(QuestResets.next_ms(0, _pack([])), QuestResets.GamePeriod.NEVER_MS)


func _next(after: String, resets: Array) -> String:
	return IsoTime.from_unix_ms(QuestResets.next_ms(IsoTime.to_unix_ms(after), _pack(resets)))


## Quests that start over like this, on a server whose weeks start on Friday at 4.
func _pack(resets: Array) -> Pack:
	var quests := []
	for reset: String in resets:
		quests.append({"id": reset, "reset": reset, "steps": []})
	var kinds := {
		"resources": [],
		"buildings": [],
		"time": {"dayStartsAtHourUtc": 4, "weekStartsOn": "friday"},
		"quests": {"quests": quests},
	}
	return Pack.new(PackInMemory.new(kinds))
