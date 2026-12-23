extends "../support/client_test.gd"
## Quests on the fake server, asked without what the client makes of it.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_PER_DAY := 24 * 3600

## A Thursday at midnight. The day of these packs starts then, and their week on Monday.
const SECONDS_TO_NEXT_WEEK := 4 * SECONDS_PER_DAY


func test_counts_what_happened_for_every_step_it_fits() -> void:
	await _play_with([_quest("daily", [_builds(1, 1), _builds(5, 2), _trainings(1)])])
	server.add_build("hall", 5)
	server.skip(5)

	assert_eq(await _points("daily"), [1.0, 2.0, 0.0])


func test_counts_nothing_for_a_locked_quest() -> void:
	var locked := _quest("daily", [_builds(1)], {"requires": [_hall(3)]})
	await _play_with([locked])
	server.add_build("hall", 5)
	server.skip(5)
	assert_eq(await _points("daily"), [0.0])

	# The build that opens it counts.
	server.set_level("hall", 2)
	server.add_build("hall", 5)
	server.skip(5)
	assert_eq(await _points("daily"), [1.0])


func test_the_claim_that_opens_a_quest_counts_for_it() -> void:
	var claims := {"count": {"on": "quest.claimed", "points": 1}, "target": 5, "reward": {}}
	var first := _quest("first", [_reach(1), _reach(1)], {"reset": "none"})
	await _play_with([_quest("second", [claims], {"after": "first"}), first])
	await _claim("first", 1)
	assert_eq(await _points("second"), [0.0])
	await _claim("first", 0)

	assert_eq(await _points("second"), [1.0])
	assert_false(await _is_locked("second"))


func test_pays_at_the_end_of_the_day_what_was_reached_and_not_claimed() -> void:
	await _play_with([_quest("daily", [_builds(1), _builds(1), _builds(2), _reach(2)])])
	server.add_build("hall", 0)
	server.skip(1)
	await _claim("daily", 0)
	assert_eq(await _food(), 10.0)
	server.skip(SECONDS_PER_DAY - 2)
	assert_eq(await _food(), 10.0)
	server.skip(1)
	assert_eq(await _food(), 30.0)
	assert_eq(await _points("daily"), [0.0, 0.0, 0.0, 0.0])
	assert_false(await _is_claimed("daily", 0))

	# A step that asks for levels is reached again every day.
	server.skip(3 * SECONDS_PER_DAY)
	assert_eq(await _food(), 60.0)


func test_pays_a_week_at_its_end_and_a_permanent_quest_never() -> void:
	var weekly := _quest("weekly", [_builds(1)], {"reset": "weekly"})
	await _play_with([weekly, _quest("once", [_builds(1)], {"reset": "none"})])
	server.set_quest_points("weekly", 0, 1)
	server.set_quest_points("once", 0, 1)
	server.skip(SECONDS_TO_NEXT_WEEK - 1)
	assert_eq(await _food(), 0.0)
	server.skip(1)
	assert_eq(await _food(), 10.0)

	server.skip(50 * SECONDS_PER_DAY)
	assert_eq(await _food(), 10.0)
	assert_eq(await _points("once"), [1.0])


## The day before had no build, so it isn't paid.
func test_a_build_that_ends_with_the_day_counts_for_the_next_one() -> void:
	await _play_with([_quest("daily", [_builds(1), _reach(2)])])
	server.add_build("hall", SECONDS_PER_DAY)
	server.skip(SECONDS_PER_DAY)

	assert_eq(await _food(), 0.0)
	assert_eq(await _points("daily"), [1.0, 0.0])


func test_a_locked_quest_pays_only_for_what_was_counted() -> void:
	var locked := {"requires": [_hall(5)]}
	await _play_with([_quest("daily", [_reach(1), _builds(1)], locked)])
	server.skip(SECONDS_PER_DAY)
	assert_eq(await _food(), 0.0)

	server.set_quest_points("daily", 1, 1)
	server.skip(SECONDS_PER_DAY)
	assert_eq(await _food(), 10.0)


func test_a_claim_that_is_sent_again_gives_the_first_answer() -> void:
	await _play_with([_quest("daily", [_reach(1)])])
	var claim := RequestScript.action(_path("/quests/daily/claim"), {"step": 0})
	var first := await _send(claim)
	server.skip(SECONDS_PER_DAY)
	var second := await _send(claim)

	assert_eq([first.status, first.body.resources], [200, {"food": 10.0}])
	assert_eq([second.status, second.body], [first.status, first.body])
	assert_false(await _is_claimed("daily", 0))


func test_refuses_a_claim_with_the_status_of_the_engine() -> void:
	var locked := _quest("locked", [_reach(1)], {"after": "once"})
	await _play_with([_quest("once", [_reach(1), _reach(2)], {"reset": "none"}), locked])
	await _claim("once", 0)

	assert_eq(await _refusal("wand", 0), [404, "UNKNOWN_QUEST"])
	assert_eq(await _refusal("once", 2), [400, "UNKNOWN_STEP"])
	assert_eq(await _refusal("once", -1), [400, "BAD_REQUEST"])
	assert_eq(await _refusal("wand", -1), [400, "BAD_REQUEST"])
	assert_eq(await _refusal("locked", 0), [409, "QUEST_LOCKED"])
	assert_eq(await _refusal("once", 0), [409, "ALREADY_CLAIMED"])
	assert_eq(await _refusal("once", 1), [409, "STEP_NOT_REACHED"])


## All that a quest owes is in one report, and one that owes nothing has none.
func test_reports_what_the_steps_gave_together() -> void:
	var rewards := [
		{"resources": {"food": 60}, "items": {"key": 1}},
		{"resources": {"food": 70}, "items": {"key": 2}},
		{"items": {"key": 4}},
	]
	var steps := [_builds(1), _builds(1), _builds(9)]
	for index: int in 3:
		steps[index]["reward"] = rewards[index]
	await _play_with([_quest("owes", steps), _quest("owes-nothing", [_builds(9)])])
	server.set_quest_points("owes", 0, 1)
	server.set_quest_points("owes", 1, 1)
	server.skip(24 * 3600)

	var answer := await _send(RequestScript.read(_path("/reports")))
	var reports: Array = answer.body.reports
	assert_eq(reports.size(), 1)
	var payload: Dictionary = reports[0].payload
	assert_eq([payload.questId, payload.steps], ["owes", [0.0, 1.0]])
	assert_eq([payload.reward], [{"resources": {"food": 100.0}, "items": {"key": 3.0}}])


## Both end at the same moment. The build comes first, and opens what the training counts for.
func test_jobs_that_end_together_count_in_the_order_of_the_engine() -> void:
	await _play_with([_quest("daily", [_trainings(1)], {"requires": [_hall(2)]})])
	server.add_training("guard", 3, 5)
	server.add_build("hall", 5)
	server.skip(5)

	assert_eq(await _points("daily"), [3.0])


## The tower ends first, while the hall isn't there yet. So only the hall counts.
func test_a_build_that_ends_together_with_another_does_not_have_it_yet() -> void:
	await _play_with([_quest("daily", [_builds(1)], {"requires": [_hall(2)]})])
	server.add_build("tower", 5)
	server.add_build("hall", 5)
	server.skip(5)

	assert_eq(await _points("daily"), [1.0])


## The engine writes it like the pack does: nothing when it is one.
func test_says_how_many_buildings_are_missing() -> void:
	var several := _hall(2).merged({"count": 3})
	await _play_with([_quest("daily", [_step({"reach": [several, _hall(2)]})])])

	var counts := (await _unmet("daily", 0)).map(
		func(missing: Dictionary) -> float: return missing.get("count", 0.0)
	)
	assert_eq(counts, [3.0, 0.0])


## Signs in on a server whose pack has these quests. The base starts with a hall and no food.
func _play_with(quests: Array) -> void:
	var levels := []
	for level: int in 9:
		levels.append({"buildSeconds": 1})
	var kinds := {
		"resources": [{"id": "food", "defaultStorage": 100}],
		"buildings":
		[{"id": "hall", "startingLevel": 1, "levels": levels}, {"id": "tower", "levels": levels}],
		"units": [{"id": "guard", "trainSeconds": 1, "trainedIn": "hall"}],
		"quests": {"quests": quests},
	}
	client.sign_out()
	server = FourXFakeServer.new(PackInMemory.new(kinds), clock)
	line.switch_to(server)
	await client.sign_in()


func _quest(id: String, steps: Array, more: Dictionary = {}) -> Dictionary:
	return more.merged({"id": id, "reset": "daily", "steps": steps})


func _builds(target: int, points: int = 1) -> Dictionary:
	return _step({"count": {"on": "building.upgraded", "points": points}, "target": target})


func _trainings(target: int) -> Dictionary:
	var rule := {"on": "unit.trained", "points": {"per": "count", "points": 1}}
	return _step({"count": rule, "target": target})


func _reach(level: int) -> Dictionary:
	return _step({"reach": [_hall(level)]})


func _step(goal: Dictionary) -> Dictionary:
	return goal.merged({"reward": {"resources": {"food": 10}}})


func _hall(level: int) -> Dictionary:
	return {"buildingId": "hall", "level": level}


func _view(quest_id: String) -> Dictionary:
	var answer := await _send(RequestScript.read(_path("/quests")))
	for quest: Dictionary in answer.body.quests:
		if quest.questId == quest_id:
			return quest

	return {}


## The points of every step, 0 for one that asks for levels.
func _points(quest_id: String) -> Array:
	var steps: Array = (await _view(quest_id)).steps
	return steps.map(func(step: Dictionary) -> float: return step.get("points", 0.0))


func _unmet(quest_id: String, step: int) -> Array:
	return (await _view(quest_id)).steps[step].unmet


func _is_locked(quest_id: String) -> bool:
	return (await _view(quest_id)).locked


func _is_claimed(quest_id: String, step: int) -> bool:
	return (await _view(quest_id)).steps[step].claimed


func _food() -> float:
	return (await _send(RequestScript.read(_path("")))).body.resources.food.amount


func _claim(quest_id: String, step: int) -> Answer:
	var path := _path("/quests/%s/claim" % quest_id)
	return await _send(RequestScript.action(path, {"step": step}))


func _refusal(quest_id: String, step: int) -> Array:
	var answer := await _claim(quest_id, step)
	return [answer.status, answer.code()]


func _path(under_the_base: String) -> String:
	return "/bases/%s%s" % [sessions.find_session("line").base_id, under_the_base]


## Over the client's courier, which gets a new token when a day has passed.
func _send(request: FourXConnection.Request) -> Answer:
	return await client._courier.deliver(request)
