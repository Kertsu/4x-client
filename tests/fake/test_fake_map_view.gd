extends "../support/client_test.gd"
## What the fake server shows of its map, and what a game can put there. The refusals are the
## engine's, for requests that the client never sends.

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const AREA := "x=0&y=0&width=3&height=3"


func before_each() -> void:
	super()
	await client.sign_in()


func test_refuses_what_the_engine_refuses() -> void:
	var cases: Dictionary[String, String] = {
		"x=0&y=0&width=3": "INVALID_VIEWPORT",
		"x=-1&y=0&width=3&height=3": "INVALID_VIEWPORT",
		"x=0&y=0&width=3&height=0": "INVALID_VIEWPORT",
		"x=0&y=0&width=3&height=4": "VIEWPORT_TOO_LARGE",
	}
	for area: String in cases:
		assert_eq((await _show(area)).code(), cases[area], area)

	assert_eq((await _show(AREA, "another world")).code(), "UNKNOWN_WORLD")
	assert_true((await _show(AREA)).is_ok())


## The engine counts the tiles after it has cut off what is outside.
func test_what_is_outside_of_the_map_does_not_count() -> void:
	assert_true((await _show("x=4&y=0&width=900&height=5")).is_ok())
	var beyond := await _show("x=9&y=9&width=9&height=9")
	assert_true(beyond.is_ok())
	var bases: Array = beyond.body["bases"]
	assert_eq(bases, [])


func test_a_player_needs_a_free_place() -> void:
	assert_eq(server.add_player("Lost", Vector2i(0, 0)), "")
	assert_push_error("The fake server has no place for Lost.")
	assert_ne(server.add_player(), "")
	assert_eq(server.add_player(), "")
	assert_push_error("The fake server has no place for a base.")


## With an id of the test's own, because the pack bans some words, and a random one can have one of
## them in it. Then the name is shorter.
func test_a_name_is_as_long_as_the_pack_allows() -> void:
	server._profiles.add("12345678-0000", "")
	server._map_view.add_base("12345678-0000", server._map.take_any())
	var names: Array[String] = []
	for entry: JsonRecord in JsonRecord.of((await _show(AREA)).body, "", []).records("bases"):
		names.append(entry.record("profile").text("name"))

	assert_eq(names.size(), 2)
	assert_has(names, "Base-1234567")


func test_can_show_whatever_a_player_wrote() -> void:
	server.set_profile(server.add_player(), "first", "", "a\vb")

	assert_true((await _show(AREA)).is_ok())


func test_shows_bases_from_left_to_right() -> void:
	server.add_player()
	var places: Array[int] = []
	for entry: JsonRecord in JsonRecord.of((await _show(AREA)).body, "", []).records("bases"):
		places.append(entry.whole_number("x"))

	assert_eq(places, [0, 2] as Array[int])


func test_says_when_an_army_is_back_until_it_is() -> void:
	server.beat_spawn("den", 5)
	clock.advance(4.9)
	var den := JsonRecord.of((await _show(AREA)).body, "", []).records("spawns")[0]
	assert_false(den.flag("up"))
	assert_true(den.has("respawnsAt"))

	clock.advance(0.1)
	den = JsonRecord.of((await _show(AREA)).body, "", []).records("spawns")[0]
	assert_true(den.flag("up"))
	assert_false(den.has("respawnsAt"))


func test_says_when_something_is_not_there() -> void:
	server.beat_spawn("dne", 5)
	server.set_node("medow", 5)
	server.empty_node("medow", 5)
	server.set_profile("nobody", "plain")

	assert_push_error_count(4)


func test_somebody_leaves_and_an_army_is_beaten_again() -> void:
	var other := server.add_player()
	server.set_node("meadow", 10, other)
	server.beat_spawn("den", 5)
	server.set_node("meadow", 10)
	server.beat_spawn("den", 60)
	clock.advance(10)

	var shown := JsonRecord.of((await _show(AREA)).body, "", [])
	assert_eq(shown.records("nodes")[0].number("left"), 10.0)
	assert_false(shown.records("nodes")[0].has("occupiedBy"))
	assert_false(shown.records("spawns")[0].flag("up"))


## Nobody has read a base since the march arrived.
func test_whoever_looks_at_the_map_first_sees_who_was_there() -> void:
	server.set_units("guard", 4)
	await client.marches.send_to_spawn("den", {"guard": 4})
	server.skip(3)
	assert_false(await _is_there("den"))


## The march had beaten the army before, so it won all the same.
func test_a_call_comes_after_what_has_happened_by_then() -> void:
	server.set_units("guard", 4)
	await client.marches.send_to_spawn("den", {"guard": 4})
	server.skip(3)
	server.beat_spawn("den", 1)
	server.skip(1)
	assert_true(await _is_there("den"))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(finished(), ["den won"])


func _is_there(spawn_id: String) -> bool:
	for spawn: JsonRecord in JsonRecord.of((await _show(AREA)).body, "", []).records("spawns"):
		if spawn.text("id") == spawn_id:
			return spawn.flag("up")

	return false


func _show(area: String, world_id: String = server._map.world_id) -> FourXConnection.Answer:
	var request := RequestScript.read("/map?worldId=%s&%s" % [world_id.uri_encode(), area])
	request.token = line.sent[-1].token
	return await server.send(request)
