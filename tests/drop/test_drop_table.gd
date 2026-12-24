extends GutTest
## What the client takes from the server's answers about chances and guarantees.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const DropTable := preload("res://addons/4x_client/drop/drop_table.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const RollCounts := preload("res://addons/4x_client/drop/roll_counts.gd")

const ENTRIES := [
	{"entryId": "hero", "chance": 0.0001, "reward": {"resources": {}, "items": {"scroll": 1}}},
	{"entryId": "dust", "chance": 99.9999, "reward": {"resources": {"food": 5}, "items": {}}},
]

var problems: Array[String]


func before_each() -> void:
	problems = []


func test_has_every_entry_in_the_order_of_the_table() -> void:
	var table := _table({"drop": "egg", "entries": ENTRIES, "guarantee": null})

	assert_eq(problems, [])
	assert_eq(table.chances.size(), 2)
	assert_eq([table.chances[0].entry_id, table.chances[0].percent], ["hero", 0.0001])
	assert_eq(table.chances[0].reward.items, {"scroll": 1})
	assert_eq([table.chances[1].entry_id, table.chances[1].percent], ["dust", 99.9999])
	assert_eq(table.chances[1].reward.resources, {"food": 5})
	assert_eq([table.has_guarantee, table.refusal], [false, ""])
	assert_false(table.chances[0].is_guaranteed)
	assert_eq(table.old_from_ms, 300_007)


func test_marks_what_the_guarantee_is_about() -> void:
	var guarantee := {"within": 30, "entries": ["hero"]}
	var table := _table({"drop": "egg", "entries": ENTRIES, "guarantee": guarantee})

	assert_true(table.has_guarantee)
	assert_true(table.chances[0].is_guaranteed)
	assert_false(table.chances[1].is_guaranteed)


func test_notes_what_it_can_not_read() -> void:
	_table({"entries": [{"entryId": "hero", "chance": "small", "reward": {}}]})
	assert_eq(problems, ["entries[0].chance should be a number"])


func test_only_some_refusals_say_how_the_table_is() -> void:
	assert_eq(DropTable.refused("ODDS_HIDDEN", 7).refusal, "ODDS_HIDDEN")
	assert_eq(DropTable.refused("UNKNOWN_DROP", 7).old_from_ms, 300_007)
	assert_null(DropTable.refused("RATE_LIMITED", 7))


func test_finds_the_count_of_an_item_or_the_shared_one() -> void:
	var counts := _counts(
		[
			{"drop": "wheel", "itemId": "red", "count": 1, "guaranteedIn": 3},
			{"drop": "wheel", "itemId": "blue", "count": 3, "guaranteedIn": 1},
			{"drop": "chest", "itemId": null, "count": 0, "guaranteedIn": 9},
		]
	)

	assert_eq(problems, [])
	assert_eq(counts.guaranteed_in("wheel", "red"), 3)
	assert_eq(counts.guaranteed_in("wheel", "blue"), 1)
	assert_eq(counts.guaranteed_in("wheel", "green"), 0)
	assert_eq(counts.guaranteed_in("chest", "any"), 9)
	assert_eq(counts.guaranteed_in("chest", "red"), 9, "it counts on another table alone")
	assert_eq(counts.old_from_ms, 300_007)


func test_no_guarantee_anywhere_is_an_empty_list() -> void:
	assert_eq(_counts([]).guaranteed_in("wheel", "red"), 0)
	assert_eq(problems, [])


func _table(answer: Dictionary) -> DropTable:
	return DropTable.of(JsonRecord.of(answer, "", problems), 7)


## The way it comes from the server.
func _counts(list: Array) -> RollCounts:
	var answer := Answer.of(200, JSON.stringify(list))
	return RollCounts.of(JsonRecord.of(answer.body, "", problems), 7)
