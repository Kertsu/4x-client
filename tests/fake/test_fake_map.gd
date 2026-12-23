extends GutTest
## Where the fake server puts its bases, by the engine's rules in
## `docs/content-pack/map-encounters-marches.md`.

const FakeMap := preload("res://addons/4x_client/fake/fake_map.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const MapDefinition := preload("res://addons/4x_client/pack/map_definition.gd")


func test_fills_the_edge_before_the_inside() -> void:
	var map := _map_of(12, 14)
	var inside := Rect2i(4, 4, 4, 6)
	var tiles: Array[Vector2i] = []
	for index: int in 42:
		assert_false(map.is_full())
		tiles.append(map.take_any())

	assert_true(map.is_full())
	assert_eq(_distinct(tiles), 42)
	for index: int in 42:
		assert_eq(tiles[index] % 2, Vector2i.ZERO, "starts at a block")
		assert_eq(inside.has_point(tiles[index]), index >= 36, "base %d" % index)


func test_puts_no_base_on_what_the_pack_has() -> void:
	var points := {"spawns": [_point("den", 3, 0)], "nodes": [_point("meadow", 0, 3)]}
	var map := _map_of(4, 4, points)
	var tiles: Array[Vector2i] = [map.take_any(), map.take_any()]
	tiles.sort()

	assert_true(map.is_full())
	assert_eq(tiles, [Vector2i(0, 0), Vector2i(2, 2)] as Array[Vector2i])


## A spawn can stand there all the same.
func test_puts_no_base_on_what_is_left_over_at_the_side() -> void:
	var map := _map_of(5, 3, {"spawns": [_point("den", 4, 2)]})
	var tiles: Array[Vector2i] = [map.take_any(), map.take_any()]
	tiles.sort()

	assert_true(map.is_full())
	assert_eq(tiles, [Vector2i(0, 0), Vector2i(2, 0)] as Array[Vector2i])


func test_gives_the_place_that_was_asked_for() -> void:
	var map := _map_of(5, 4, {"spawns": [_point("den", 1, 1)]})

	assert_eq(map.take_at(Vector2i(3, 1)), Vector2i(2, 0))
	assert_eq(map.take_at(Vector2i(2, 0)), FakeMap.NOWHERE, "taken")
	assert_eq(map.take_at(Vector2i(0, 0)), FakeMap.NOWHERE, "the spawn's block")
	assert_eq(map.take_at(Vector2i(4, 0)), FakeMap.NOWHERE, "left over at the side")
	assert_eq(map.take_at(Vector2i(-1, 2)), FakeMap.NOWHERE, "outside")
	assert_eq(map.take_at(Vector2i(0, 9)), FakeMap.NOWHERE, "outside")

	var others: Array[Vector2i] = [map.take_any(), map.take_any()]
	others.sort()
	assert_eq(others, [Vector2i(0, 2), Vector2i(2, 2)] as Array[Vector2i])
	assert_true(map.is_full())


func _map_of(width: int, height: int, points: Dictionary = {}) -> FakeMap:
	var layout := {"width": width, "height": height, "secondsPerTile": 1}.merged(points)
	var problems: Array[String] = []
	var map := FakeMap.new(MapDefinition.new(JsonRecord.of(layout, "", problems)))
	assert_eq(problems, [])
	return map


## A spawn or a node, with everything either of them needs.
func _point(id: String, x: int, y: int) -> Dictionary:
	var spawn := {"encounterId": "wolves", "level": 1, "respawnSeconds": 60}
	return {"id": id, "x": x, "y": y, "resource": "a", "amount": 1, "ratePerHour": 1}.merged(spawn)


func _distinct(tiles: Array[Vector2i]) -> int:
	var found := {}
	for tile: Vector2i in tiles:
		found[tile] = true
	return found.size()
