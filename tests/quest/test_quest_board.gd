extends GutTest
## What the client makes of the engine's answer about quests.

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const QuestBoard := preload("res://addons/4x_client/quest/quest_board.gd")

const NOW := "2026-03-03T12:00:00.000Z"
const TONIGHT := "2026-03-04T04:00:00.000Z"
const HALL := {"buildingId": "hall", "level": 2}
const ARCHERY := {"researchId": "archery", "level": 1}


func test_a_step_that_counts_has_points_and_a_target() -> void:
	var step := _step(_count(2, 5))
	assert_eq([step.progress, step.goal], [2, 5])
	assert_eq([step.is_reached, step.is_claimed, step.is_waiting], [false, false, false])
	assert_eq(step.missing.size(), 0)
	assert_eq(step.reward.resources, {"food": 5})

	step = _step(_count(8, 5))
	assert_eq([step.progress, step.goal], [8, 5])
	assert_eq([step.is_reached, step.is_claimed, step.is_waiting], [true, false, true])

	step = _step(_count(8, 5, true))
	assert_eq([step.is_reached, step.is_claimed, step.is_waiting], [true, true, false])


func test_a_step_that_asks_for_levels_says_which_are_missing() -> void:
	var either := {"anyOf": [HALL, ARCHERY]}
	var step := _step(_reach([HALL, ARCHERY, either], [ARCHERY, either]))
	assert_eq([step.progress, step.goal, step.is_reached], [1, 3, false])
	assert_eq(step.missing.size(), 2)
	assert_eq(step.missing[0].reason, "PREREQUISITE_NOT_MET")
	var first := step.missing[0].any_of[0]
	assert_eq([first.kind, first.id, first.level], ["research", "archery", 1])
	assert_eq(step.missing[1].any_of.size(), 2)

	step = _step(_reach([HALL], []))
	assert_eq([step.progress, step.goal, step.is_waiting], [1, 1, true])


func test_nothing_waits_in_a_locked_quest() -> void:
	var quest := _quest("later", [_count(5, 5)]).merged({"locked": true, "unmet": [HALL]}, true)
	var board := _board([quest, _quest("now", [_count(5, 5), _count(6, 5), _count(1, 5)])])

	assert_true(board.quests[0].is_locked)
	assert_eq(board.quests[0].missing[0].any_of[0].id, "hall")
	assert_false(board.quests[0].steps[0].is_waiting)
	assert_eq(board.waiting(), 2)


func test_a_quest_waits_for_the_one_before_it_until_that_is_all_claimed() -> void:
	var after := {"after": "first", "locked": true}
	var second := _quest("second", [_count(0, 5)]).merged(after, true)
	var board := _board([_quest("first", [_count(5, 5, true), _count(5, 5)]), second])
	assert_eq(board.quests[1].waits_for, "first")
	assert_eq(board.quests[1].missing.size(), 0)

	# It is locked all the same, for something else.
	var third := second.merged({"unmet": [HALL]}, true)
	board = _board([third, _quest("first", [_count(5, 5, true)])])
	assert_eq(board.quests[0].waits_for, "")
	assert_eq(board.quests[0].missing.size(), 1)

	board = _board([second.merged({"locked": false}, true)])
	assert_eq(board.quests[0].waits_for, "")


func test_holds_until_the_first_quest_starts_over() -> void:
	var weekly := _quest("weekly", []).merged({"resetsAt": "2026-03-09T04:00:00.000Z"}, true)
	var daily := _quest("daily", []).merged({"resetsAt": TONIGHT, "reset": "daily"}, true)

	assert_eq(IsoTime.from_unix_ms(_board([weekly, daily]).old_from_ms), TONIGHT)
	assert_eq(_board([_quest("permanent", [])]).old_from_ms, QuestBoard.NEVER_MS)
	assert_eq(_board([]).old_from_ms, QuestBoard.NEVER_MS)
	assert_eq(_board([daily]).quests[0].reset, FourXQuest.DAILY)


## The client's day has begun, and the server that answers isn't there yet.
func test_an_answer_about_a_day_that_is_over_is_soon_old() -> void:
	var daily := _quest("daily", []).merged({"resetsAt": TONIGHT}, true)
	var board := _board([daily], TONIGHT)

	assert_eq(board.old_from_ms, IsoTime.to_unix_ms(TONIGHT) + QuestBoard.BEHIND_MS)


func _board(quests: Array, at: String = NOW) -> QuestBoard:
	var problems: Array[String] = []
	var answer := JsonRecord.of({"quests": quests}, "", problems)
	var board := QuestBoard.of(answer, IsoTime.to_unix_ms(at))
	assert_eq(problems, [])
	return board


func _step(step: Dictionary) -> FourXQuestStep:
	return _board([_quest("only", [step])]).quests[0].steps[0]


## As the engine describes them.
func _quest(id: String, steps: Array) -> Dictionary:
	return {
		"questId": id,
		"reset": "none",
		"periodStart": null,
		"resetsAt": null,
		"locked": false,
		"unmet": [],
		"steps": steps,
	}


func _count(points: int, target: int, is_claimed: bool = false) -> Dictionary:
	return {
		"count": {"on": "unit.trained", "where": {}, "points": 1},
		"target": target,
		"points": points,
		"reached": points >= target,
		"claimed": is_claimed,
		"reward": {"resources": {"food": 5}, "items": {}},
		"activity": 0,
	}


func _reach(asked: Array, unmet: Array) -> Dictionary:
	return {
		"reach": asked,
		"unmet": unmet,
		"reached": unmet.is_empty(),
		"claimed": false,
		"reward": {"resources": {}, "items": {}},
		"activity": 0,
	}
