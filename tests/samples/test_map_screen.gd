extends GutTest
## The sample of the map still works with the add-on as it is now. It plays in real time, like a
## person would.

const MapScreen := preload("res://samples/map_screen/map_screen.tscn")
const MapView := preload("res://samples/map_screen/map_view.gd")

const LONGEST_WAIT_SECONDS := 5.0

var screen: Node
var map: MapView


func before_each() -> void:
	screen = MapScreen.instantiate()
	add_child_autofree(screen)
	map = screen.get_node("%Map")
	await _until(func() -> bool: return _text_of("%Status").begins_with("Bases here"))


func test_shows_the_base_of_the_player() -> void:
	assert_string_contains(_text_of("%Details"), "(you)")
	assert_true(map.area().encloses(map.client.map.home()))


func test_can_be_dragged_to_another_part_of_the_map() -> void:
	var before := map.area()
	var home := map.client.map.home().position
	var middle := map.client.map.size() / 2
	for step: int in 20:
		_drag(Vector2(home - middle).normalized() * 60)
	assert_false(map.area().intersects(before))

	await _until(func() -> bool: return map.client.map.is_known(map.area()))
	assert_gt(map.client.map.spawns_in(map.area()).size(), 0)
	_press("Home")
	assert_eq(map.area(), before)


func test_shows_an_army_that_is_beaten() -> void:
	await _go_to_the_middle()
	_press("Beat an army")
	await _until(func() -> bool: return _text_of("%Details").contains("Back in"))


func test_shows_a_place_to_gather_from() -> void:
	await _go_to_the_middle()
	_press("Empty a place")
	await _until(func() -> bool: return _text_of("%Details").contains("Full again in"))


func test_says_what_was_tapped() -> void:
	await _go_to_the_middle()
	var spawn := map.client.map.spawns_in(map.area())[0]
	map.go_to(Rect2i(spawn.tile, Vector2i.ONE))
	_click(map.size / 2.0)

	assert_string_starts_with(_text_of("%Details"), "bandits level %d" % spawn.level)


## Where the base is, is up to chance. Here there is always something to see.
func _go_to_the_middle() -> void:
	map.go_to(Rect2i(map.client.map.size() / 2, Vector2i.ONE))
	await _until(func() -> bool: return map.client.map.is_known(map.area()))


func _until(is_so: Callable) -> void:
	var has_come: bool = await wait_until(is_so, LONGEST_WAIT_SECONDS)
	assert_true(has_come)


func _text_of(label_name: String) -> String:
	var label: Label = screen.get_node(label_name)
	return label.text


func _drag(pixels: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = pixels
	map._gui_input(motion)


func _click(place: Vector2) -> void:
	for is_pressed: bool in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.position = place
		press.pressed = is_pressed
		map._gui_input(press)


func _press(text: String) -> void:
	for button: Button in screen.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return

	fail_test("There is no button %s." % text)
