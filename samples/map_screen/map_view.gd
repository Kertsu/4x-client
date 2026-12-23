extends Control
## Draws what the client knows of the map and can be dragged around. A game would draw this with
## sprites. What it asks the client is the same.

signal tapped(tile: Vector2i)

const TILE_PIXELS := 24.0
## What moves less than this between press and release is a tap.
const LONGEST_TAP_PIXELS := 8.0

const GROUND := Color("36502f")
const LINES := Color(1, 1, 1, 0.06)
const OWN := Color("4fb3ff")
const OTHER := Color("d9dde3")
const ARMY := Color("e2574c")
const GONE := Color(1, 1, 1, 0.25)
const PLACE := Color("e8c04a")
const MARCH_PIXELS := 5.0

const LINES_EVERY := 2
const FONT_SIZE := 12

## Null until the player is in.
var client: FourXClient

## The place that is in the middle of the screen, in tiles.
var _middle := Vector2.ZERO
var _dragged_pixels := 0.0


func _ready() -> void:
	clip_contents = true
	resized.connect(queue_redraw)


## What the camera shows, in tiles.
func area() -> Rect2i:
	var first := Vector2i((_middle - size / TILE_PIXELS / 2.0).floor())
	var end := Vector2i((_middle + size / TILE_PIXELS / 2.0).ceil())
	return Rect2i(first, end - first)


func go_to(tiles: Rect2i) -> void:
	_middle = Rect2(tiles).get_center()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if press and press.button_index == MOUSE_BUTTON_LEFT:
		if press.pressed:
			_dragged_pixels = 0.0
		elif _dragged_pixels < LONGEST_TAP_PIXELS:
			tapped.emit(Vector2i(_to_tiles(press.position).floor()))
	elif motion and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_dragged_pixels += motion.relative.length()
		_middle = (_middle - motion.relative / TILE_PIXELS).clamp(
			Vector2.ZERO, Vector2(client.map.size()) if client else Vector2.ZERO
		)
		queue_redraw()


## It asks the client every time it draws, also while it is dragged.
func _draw() -> void:
	if not client:
		return

	_draw_ground()
	var shown := area()
	for node: FourXMapNode in client.map.nodes_in(shown):
		var colour := PLACE if node.left > 0 else GONE
		draw_rect(_on_screen(Rect2(node.tile, Vector2.ONE)).grow(-4), colour)
		_write(node.tile, "%s %d" % [node.resource_id, node.left], colour)
	for spawn: FourXMapSpawn in client.map.spawns_in(shown):
		var colour := ARMY if spawn.is_there else GONE
		var tile := _on_screen(Rect2(spawn.tile, Vector2.ONE))
		draw_circle(tile.get_center(), tile.size.x / 2.0, colour)
		_write(spawn.tile, "level %d" % spawn.level, colour)
	for base: FourXMapBase in client.map.bases_in(shown):
		var colour := OWN if base.is_own else OTHER
		draw_rect(_on_screen(base.tiles).grow(-2), colour)
		_write(base.tiles.position + Vector2i.DOWN, base.name, colour)
	for march: FourXMarch in client.marches.all():
		if march.phase != FourXMarch.HOME:
			_draw_march(march)


func _draw_ground() -> void:
	var ground := _on_screen(Rect2(Vector2.ZERO, client.map.size()))
	draw_rect(ground, GROUND)
	for x: int in range(0, client.map.size().x, LINES_EVERY):
		var left := ground.position.x + x * TILE_PIXELS
		draw_line(Vector2(left, ground.position.y), Vector2(left, ground.end.y), LINES)
	for y: int in range(0, client.map.size().y, LINES_EVERY):
		var top := ground.position.y + y * TILE_PIXELS
		draw_line(Vector2(ground.position.x, top), Vector2(ground.end.x, top), LINES)


## Where it is, and the way between its target and the base. Nobody walks home when all are lost.
func _draw_march(march: FourXMarch) -> void:
	var colour := OWN if march.losses != march.army else GONE
	var target := _to_pixels(Vector2(march.tile) + Vector2.ONE / 2.0)
	draw_line(_to_pixels(Rect2(client.map.home()).get_center()), target, colour)
	draw_circle(_to_pixels(client.marches.position_of(march)), MARCH_PIXELS, colour)


func _write(under: Vector2i, text: String, colour: Color) -> void:
	var place := _on_screen(Rect2(under, Vector2.ONE))
	var start := Vector2(place.position.x, place.end.y + FONT_SIZE)
	draw_string(
		get_theme_default_font(), start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, colour
	)


func _on_screen(tiles: Rect2) -> Rect2:
	return Rect2(_to_pixels(tiles.position), tiles.size * TILE_PIXELS)


func _to_pixels(place: Vector2) -> Vector2:
	return (place - _middle) * TILE_PIXELS + size / 2.0


func _to_tiles(pixels: Vector2) -> Vector2:
	return (pixels - size / 2.0) / TILE_PIXELS + _middle
