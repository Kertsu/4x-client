extends GutTest
## Which piece is right when two of them don't agree about a base. Pieces have 10 × 10 tiles here.

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const MapBases := preload("res://addons/4x_client/map/map_bases.gd")
const MapDefinition := preload("res://addons/4x_client/pack/map_definition.gd")
const MapGrid := preload("res://addons/4x_client/map/map_grid.gd")

const LEFT := Vector2i(0, 0)
const RIGHT := Vector2i(1, 0)
const FAR := Vector2i(5, 5)

var bases: MapBases


func before_each() -> void:
	var layout := {"width": 100, "height": 100, "secondsPerTile": 1, "maxViewportArea": 100}
	bases = MapBases.new(MapGrid.new(MapDefinition.new(JsonRecord.of(layout, "", []))))


func test_a_base_in_two_pieces_is_there_once() -> void:
	bases.take(LEFT, [_base("a", 9, 3), _base("b", 0, 0)])
	bases.take(RIGHT, [_base("a", 9, 3)])

	assert_eq(_seen([LEFT]), {"a": Vector2i(9, 3), "b": Vector2i(0, 0)})
	assert_eq(_seen([RIGHT]), {"a": Vector2i(9, 3)})
	assert_eq(bases.in_pieces([LEFT, RIGHT]).size(), 2)


func test_a_base_that_moved_is_only_where_it_was_seen_last() -> void:
	bases.take(LEFT, [_base("a", 3, 3)])
	bases.take(FAR, [_base("a", 55, 55)])
	assert_eq(_seen([LEFT]), {})
	assert_eq(_seen([LEFT, FAR]), {"a": Vector2i(55, 55)})

	bases.take(LEFT, [_base("a", 3, 3)])
	assert_eq(_seen([LEFT, FAR]), {"a": Vector2i(3, 3)})


## The piece beside it is older, and doesn't have the base yet.
func test_a_base_that_came_is_in_every_piece_it_touches() -> void:
	bases.take(LEFT, [])
	bases.take(RIGHT, [_base("a", 9, 3)])

	assert_eq(_seen([LEFT]), {"a": Vector2i(9, 3)})


func test_a_base_that_went_away_is_gone_from_every_piece() -> void:
	bases.take(LEFT, [_base("a", 9, 3), _base("b", 0, 0)])
	bases.take(RIGHT, [_base("a", 9, 3)])
	bases.take(RIGHT, [])

	assert_eq(_seen([LEFT, RIGHT]), {"b": Vector2i(0, 0)})


## The piece that says so is read for the first time.
func test_a_base_that_sticks_into_a_new_piece_has_to_be_there_too() -> void:
	bases.take(LEFT, [_base("a", 9, 3)])
	bases.take(RIGHT, [])

	assert_eq(_seen([LEFT, RIGHT]), {})


func test_the_newest_answer_says_who_it_is() -> void:
	bases.take(LEFT, [_base("a", 9, 3)])
	var newer := _base("a", 9, 3)
	newer.name = "New name"
	bases.take(RIGHT, [newer])

	assert_eq(bases.in_pieces([LEFT])[0].name, "New name")


func test_a_piece_can_be_forgotten() -> void:
	bases.take(LEFT, [_base("a", 9, 3), _base("b", 0, 0)])
	bases.take(RIGHT, [_base("a", 9, 3)])
	bases.forget(LEFT)
	assert_eq(_seen([LEFT]), {})
	assert_eq(_seen([RIGHT]), {"a": Vector2i(9, 3)})

	bases.forget(RIGHT)
	bases.forget(FAR)
	assert_eq(bases._bases.size() + bases._ids.size(), 0, "nothing stays behind")


func _base(id: String, x: int, y: int) -> FourXMapBase:
	var base := FourXMapBase.new()
	base.id = id
	base.tiles = Rect2i(x, y, 2, 2)
	return base


func _seen(pieces: Array[Vector2i]) -> Dictionary:
	var places := {}
	for base: FourXMapBase in bases.in_pieces(pieces):
		places[base.id] = base.tiles.position
	return places
