extends GutTest

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const MapDefinition := preload("res://addons/4x_client/pack/map_definition.gd")
const MapGrid := preload("res://addons/4x_client/map/map_grid.gd")

const FARTHEST := 2_147_483_647


func test_a_piece_is_as_big_as_one_request_may_be() -> void:
	var sides: Dictionary[int, int] = {
		0: 40, 1600: 40, 10_000: 40, 1599: 39, 100: 10, 99: 9, 3: 1, 1: 1
	}
	for limit: int in sides:
		assert_eq(_grid(1000, 1000, limit).side, sides[limit], "at most %d tiles" % limit)


## Every tile is in one piece, also where the map ends in the middle of one.
func test_the_pieces_cover_the_map_once() -> void:
	var grid := _grid(23, 7, 100)
	var everything := Rect2i(0, 0, 23, 7)
	var count := 0
	for piece: Vector2i in grid.pieces_in(everything):
		var tiles := grid.tiles_of(piece)
		assert_true(everything.encloses(tiles))
		assert_eq(grid.pieces_in(tiles), [piece] as Array[Vector2i])
		count += tiles.get_area()

	assert_eq(count, 23 * 7)
	assert_eq(grid.tiles_of(Vector2i(2, 0)), Rect2i(20, 0, 3, 7))


func test_finds_the_pieces_that_an_area_touches() -> void:
	var grid := _grid(100, 100, 100)

	assert_eq(grid.pieces_in(Rect2i(9, 10, 1, 1)), [Vector2i(0, 1)] as Array[Vector2i])
	assert_eq(
		grid.pieces_in(Rect2i(9, 10, 2, 10)), [Vector2i(0, 1), Vector2i(1, 1)] as Array[Vector2i]
	)


func test_leaves_out_what_is_not_on_the_map() -> void:
	var grid := _grid(50, 30)

	assert_eq(grid.clip(Rect2i(-5, -5, 10, 10)), Rect2i(0, 0, 5, 5))
	assert_eq(grid.clip(Rect2i(45, 25, 10, 10)), Rect2i(45, 25, 5, 5))
	assert_eq(grid.clip(Rect2i(-FARTHEST, 2, FARTHEST, 5)), Rect2i())
	assert_eq(grid.clip(Rect2i(10, 10, FARTHEST, FARTHEST)), Rect2i(10, 10, 40, 20))
	for area: Rect2i in [
		Rect2i(50, 0, 5, 5), Rect2i(-5, 0, 5, 5), Rect2i(3, 3, 0, 5), Rect2i(9, 9, -5, -5)
	]:
		assert_eq(grid.clip(area), Rect2i(), str(area))
		assert_eq(grid.pieces_in(area).size(), 0, str(area))


func test_the_piece_that_a_place_is_in_is_the_nearest() -> void:
	var grid := _grid(100, 100, 100)
	var place := Vector2(39.5, 10.5)
	var pieces := grid.pieces_in(Rect2i(0, 0, 100, 100))
	pieces.sort_custom(
		func(left: Vector2i, right: Vector2i) -> bool:
			return grid.distance(left, place) < grid.distance(right, place)
	)

	assert_eq(pieces.slice(0, 2), [Vector2i(3, 1), Vector2i(3, 0)] as Array[Vector2i])


func _grid(width: int, height: int, limit: int = 0) -> MapGrid:
	var layout := {"width": width, "height": height, "secondsPerTile": 1, "maxViewportArea": limit}
	return MapGrid.new(MapDefinition.new(JsonRecord.of(layout, "", [])))
