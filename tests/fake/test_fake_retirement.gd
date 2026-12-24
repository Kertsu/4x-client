extends "../support/client_test.gd"
## Quests that the fake server takes out, and those that start later. `scenarios/test_retired.gd`
## holds most of it to the engine. This is about packs that come and go.

const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const Request := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_PER_DAY := 24 * 3600


func test_a_later_pack_keeps_the_moment() -> void:
	await _play_with([_quest("deeds")])
	_build_for(1)
	_update([_quest("deeds", {"retired": true})])
	server.skip(10)
	_build_for(1)
	_update([_quest("deeds", {"retired": true})])
	assert_eq(await _progress(), {"deeds": 1.0})


func test_a_quest_that_comes_back_counts_again() -> void:
	await _play_with([_quest("deeds")])
	_update([_quest("deeds", {"retired": true})])
	_build_for(1)
	assert_eq(await _progress(), {})
	server.set_amount("food", 0)
	_update([_quest("deeds")])
	_build_for(1)
	server.skip(1)
	_update([_quest("deeds", {"retired": true})])
	assert_eq(await _progress(), {"deeds": 1.0})


## Such as for a game that starts with it. Nobody can have done anything for it by then.
func test_a_pack_that_starts_with_it_took_it_out_at_the_start() -> void:
	await _play_with([_quest("deeds", {"retired": true}), _quest("chores", {"reset": "daily"})])
	_build_for(1)
	assert_eq(await _progress(), {"chores": 1.0})


## The moment of the start counts, and that of the end doesn't.
func test_what_happens_at_the_very_moment() -> void:
	var soon := {"availableFrom": "2026-01-01T00:00:10Z"}
	await _play_with([_quest("first"), _quest("second", soon)])
	server.add_build("hut", 10)
	server.skip(10)
	assert_eq(await _progress(), {"first": 1.0, "second": 1.0})


func test_what_happens_when_it_is_taken_out_is_too_late() -> void:
	await _play_with([_quest("deeds")])
	server.add_build("hut", 5)
	server.skip(5)
	_update([_quest("deeds", {"retired": true})])
	assert_eq(await _progress(), {})


## Then it has never run, so no level counts for it.
func test_a_quest_that_starts_when_it_is_taken_out() -> void:
	var levels := [{"reach": [{"buildingId": "hall", "level": 1}], "reward": _food(5)}]
	for seconds: int in [10, 9]:
		var begins_ms := clock.wall_ms() + seconds * 1000
		var moment := Time.get_datetime_string_from_unix_time(begins_ms / 1000) + "Z"
		var quest := {"steps": levels, "availableFrom": moment}
		await _play_with([_quest("deeds", quest)])
		server.skip(10)
		_update([_quest("deeds", quest.merged({"retired": true}))])
		assert_eq((await _progress()).size(), 0 if seconds == 10 else 1)


func test_a_quest_that_has_not_started_gets_nothing_at_the_end_of_a_day() -> void:
	var tomorrow := {"reset": "daily", "availableFrom": "2026-01-02T00:00:00Z"}
	var levels := [{"reach": [{"buildingId": "hall", "level": 1}], "reward": _food(5)}]
	await _play_with([_quest("chores", tomorrow.merged({"steps": levels}))])
	server.skip(SECONDS_PER_DAY - 1)
	assert_eq([await _progress(), await _amount()], [{}, 0.0])
	server.skip(1)
	assert_eq([(await _progress()).keys(), await _amount()], [["chores"], 0.0])
	server.skip(SECONDS_PER_DAY)
	assert_eq(await _amount(), 5.0)


func _play_with(quests: Array) -> void:
	server = FourXFakeServer.new(_pack_with(quests), clock)
	client.free()
	line = Line.new(server, clock)
	sessions = SessionMemory.new()
	client = FourXClient.new(line, _pack_with(quests), sessions, clock)
	add_child_autofree(client)
	assert_true((await client.sign_in()).ok)


func _update(quests: Array) -> void:
	server.update_pack(_pack_with(quests))


func _build_for(seconds: float) -> void:
	server.add_build("hut", seconds)
	server.skip(seconds + 1)


func _pack_with(quests: Array) -> PackInMemory:
	return (
		PackInMemory
		. new(
			{
				"resources": [{"id": "food", "defaultStorage": 100}],
				"buildings":
				[
					{"id": "hall", "startingLevel": 1, "levels": [{"buildSeconds": 0}]},
					{"id": "hut", "levels": [{"buildSeconds": 1}, {"buildSeconds": 1}]},
				],
				"quests": {"quests": quests},
			}
		)
	)


func _quest(id: String, more: Dictionary = {}) -> Dictionary:
	var step := {"count": {"on": "building.upgraded", "points": 1}, "target": 1, "reward": _food(1)}
	return more.merged({"id": id, "reset": "none", "steps": [step]})


func _food(amount: int) -> Dictionary:
	return {"resources": {"food": amount}}


## The points of the first step of every quest that the server lists.
func _progress() -> Dictionary:
	var answer := await _ask("quests")
	var found := {}
	for quest: Dictionary in answer.quests:
		var step: Dictionary = quest.steps[0]
		found[quest.questId] = step.get("points", 0.0)
	return found


func _amount() -> float:
	return (await _ask("")).resources.food.amount


## Over the client's courier, which gets a new token when a day has passed.
func _ask(part: String) -> Dictionary:
	var path := "/bases/%s/%s" % [sessions.find_session("line").base_id, part]
	return (await client._courier.deliver(Request.read(path.trim_suffix("/")))).body
