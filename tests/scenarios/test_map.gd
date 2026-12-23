extends "scenario_test.gd"
## What players see of each other on the map.
##
## The map in `tests/content/` is 5 × 5 tiles with room for two bases, and what the pack puts on it
## is on its diagonal. Which base gets which place is up to chance, and `transcript.gd` says why
## that doesn't matter.

## All of the map, and a little more. Its middle is nearer to one piece than to the next, so the
## pieces are always read in the same order.
const EVERYTHING := Rect2i(0, -1, 5, 6)


func test_sees_what_is_on_the_map() -> void:
	await client.sign_in()
	assert_eq(client.map.size(), Vector2i(5, 5))
	var area := await _look_at(client, EVERYTHING)
	assert_true(client.map.is_known(area))

	var bases := client.map.bases_in(area)
	assert_eq(bases.size(), 1)
	assert_true(bases[0].is_own)
	assert_eq(bases[0].tiles, client.map.home())
	assert_string_starts_with(bases[0].name, "Base-")
	assert_eq(bases[0].avatar, "first")
	assert_eq(_ids_of(client.map.spawns_in(area)), ["cave", "den", "lair"])
	assert_eq(client.map.spawns_in(Rect2i(0, 0, 1, 1))[0].army, {"guard": 1})
	assert_eq(_ids_of(client.map.nodes_in(area)), ["meadow", "quarry"])
	assert_eq(client.map.nodes_in(Rect2i(4, 4, 1, 1))[0].left, 500)


## The other one comes while the first is looking, so the first sees them when it reads again.
func test_two_players_see_each_other() -> void:
	await client.sign_in()
	var area := await _look_at(client, EVERYTHING)
	var other := join()
	await other.client.sign_in()
	await _look_at(other.client, EVERYTHING)
	var seen := other.client.map.bases_in(area)
	assert_eq(seen.size(), 2)
	assert_eq(client.map.bases_in(area).size(), 1)

	await pass_time(8)
	await _look_at(client, EVERYTHING)
	assert_eq(client.map.bases_in(area).size(), 1, "it is not old yet")
	await pass_time(1)
	await _look_at(client, EVERYTHING)
	assert_eq(client.map.bases_in(area).size(), 2)
	var theirs := client.map.bases_in(other.client.map.home())[0]
	assert_false(theirs.is_own)
	assert_eq(theirs.tiles, other.client.map.home())
	assert_eq(other.client.map.bases_in(theirs.tiles)[0].name, theirs.name)


func test_reads_only_the_pieces_it_is_asked_for() -> void:
	await client.sign_in()
	await _look_at(client, Rect2i(4, 4, 9, 9))
	await _look_at(client, Rect2i(3, 0, 1, 1))
	assert_eq(line.sent.filter(_is_about_the_map).size(), 2)
	assert_eq(client.map.nodes_in(EVERYTHING)[0].id, "quarry")

	restart()
	await client.sign_in()
	assert_eq(client.map.nodes_in(EVERYTHING).size(), 0)


func test_every_scenario_has_a_world_to_itself() -> void:
	await client.sign_in()
	await before_each()
	await client.sign_in()
	var area := await _look_at(client, EVERYTHING)

	assert_eq(client.map.bases_in(area).size(), 1, "without the player from before")


func test_a_full_map_has_no_room_for_a_new_player() -> void:
	await client.sign_in()
	await join().client.sign_in()
	var third := join()
	assert_eq((await third.client.sign_in()).reason, "MAP_FULL")
	assert_eq((await third.client.sign_in()).reason, "MAP_FULL")

	restart()
	assert_true((await client.sign_in()).ok, "who has a base comes back")


## Asks for an area until it is known, and gives it. Where the first player has the other place, it
## is the same area in the mirror.
func _look_at(player: FourXClient, area: Rect2i) -> Rect2i:
	var home := client.map.home().position
	if home.x < home.y:
		area = Rect2i(area.position.y, area.position.x, area.size.y, area.size.x)
	player.map.is_known(area)
	await pass_time(0.5)
	return area


func _is_about_the_map(request: RequestScript) -> bool:
	return request.path.begins_with("/map")


## In the order of the alphabet.
func _ids_of(places: Array) -> Array[String]:
	var ids: Array[String] = []
	for place: Variant in places:
		if place is FourXMapSpawn:
			var spawn: FourXMapSpawn = place
			ids.append(spawn.id)
		elif place is FourXMapNode:
			var node: FourXMapNode = place
			ids.append(node.id)
	ids.sort()
	return ids
