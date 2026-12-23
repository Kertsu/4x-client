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


func test_sends_an_army_and_says_how_it_went() -> void:
	var spawn := _nearest_army()
	_look_at(spawn.tile)
	assert_string_contains(_text_of("%Missing"), "30 guards at home")
	assert_string_contains(_text_of("%Missing"), "Missing: nothing")
	_press("Send guards")
	await _until(func() -> bool: return not _march_texts().is_empty())
	assert_string_contains(_march_texts()[0], "%s: there in" % spawn.id)

	_skip(map.client.marches.travel_seconds(spawn.tile))
	await _until(func() -> bool: return _text_of("%News").begins_with("%s: won" % spawn.id))
	assert_string_contains(_march_texts()[0], "back in")
	_skip(map.client.marches.travel_seconds(spawn.tile))
	await _until(func() -> bool: return _text_of("%News").contains("back home with"))
	assert_eq(_march_texts(), [])
	var report := "Report: %s won, lost" % spawn.id
	await _until(func() -> bool: return _text_of("%Reports").begins_with(report))

	# Those of something else don't push it out.
	var server: FourXFakeServer = screen.get("_fake")
	for time: int in 3:
		server.add_report("moon.landed")
	await _until(func() -> bool: return map.client.reports.all().size() == 4)
	await wait_seconds(0.5)
	assert_true(_text_of("%Reports").begins_with(report))


func test_sends_guards_to_gather_and_calls_them_back() -> void:
	var node := await _find_node()
	_look_at(node.tile)
	assert_string_contains(_text_of("%Missing"), "can carry 100")
	assert_string_contains(_text_of("%Missing"), "Missing: nothing")
	_press("Send guards")
	await _until(func() -> bool: return not _march_texts().is_empty())
	assert_string_contains(_march_texts()[0], "%s: there in" % node.id)

	# Half a second more, or the guards would be there a moment after this.
	_skip(map.client.marches.travel_seconds(node.tile) + 0.5)
	await _until(func() -> bool: return _march_texts()[0].contains("gathering, has"))
	await _until(func() -> bool: return _text_of("%News") == "%s: gathering" % node.id)
	await _until(func() -> bool: return _text_of("%Details").contains("Your guards are gathering"))
	_skip(30)
	await _until(func() -> bool: return _march_texts()[0].contains("has 3"))
	_press("Call back")
	await _until(func() -> bool: return _text_of("%News").contains("on the way home with"))
	assert_string_contains(_march_texts()[0], "back in")
	await _until(func() -> bool: return _text_of("%Details").contains("Nobody is there"))
	_skip(map.client.marches.travel_seconds(node.tile))
	await _until(func() -> bool: return _text_of("%News").contains("gathered, back home with"))
	assert_eq(_march_texts(), [])


## With as many as the box says, first too few and then enough.
func test_lets_somebody_fight_for_a_place() -> void:
	var node := await _find_node()
	_look_at(node.tile)
	var guards: SpinBox = screen.get_node("%Guards")
	guards.value = 20
	_press("Send guards")
	await _until(func() -> bool: return not _march_texts().is_empty())
	_skip(map.client.marches.travel_seconds(node.tile) + 0.5)
	await _until(func() -> bool: return _march_texts()[0].contains("gathering, has"))
	guards.value = 5
	_press("Let somebody fight for it")
	await _until(func() -> bool: return _fights() == 1)
	assert_string_contains(_march_texts()[0], "gathering, has")
	guards.value = 30
	_press("Let somebody fight for it")
	await _until(func() -> bool: return _text_of("%News").contains("has beaten all your guards"))
	assert_string_contains(_march_texts()[0], "nobody is left")
	await _until(func() -> bool: return _text_of("%Details").contains("Somebody is gathering"))
	_skip(map.client.marches.travel_seconds(node.tile))
	await _until(func() -> bool: return _text_of("%News").contains("nobody came home"))

	guards.value = 2
	_press("Send guards")
	await _until(func() -> bool: return not _march_texts().is_empty())
	_skip(map.client.marches.travel_seconds(node.tile) + 0.5)
	await _until(func() -> bool: return _text_of("%News").contains("lost, 2 guards lost"))


## A phone shows 480 pixels of width. One long row would push everything out of view.
func test_nothing_is_wider_than_a_phone() -> void:
	await test_sends_guards_to_gather_and_calls_them_back()
	var page: Control = screen.get_node("Margin")
	assert_between(page.get_combined_minimum_size().x, 200.0, 480.0)


func test_sends_a_formation_to_gather() -> void:
	_press("Save guards")
	await _until(func() -> bool: return _text_of("%News") == "Saved")
	var node := await _find_node()
	_look_at(node.tile)
	_press("Send formation")
	await _until(func() -> bool: return not _march_texts().is_empty())
	assert_string_contains(_march_texts()[0], "%s: there in" % node.id)


func test_saves_a_formation_and_sends_it() -> void:
	assert_eq(_formation_texts(), ["Formation 1: nothing saved", "Formation 2: nothing saved"])
	var guards: SpinBox = screen.get_node("%Guards")
	guards.value = 40
	_press("Save guards")
	await _until(func() -> bool: return _text_of("%News") == "Saved")
	var expected := 'Formation 1: { "guard": 40 }, at home { "guard": 30 }'
	assert_eq(_formation_texts()[0], expected)

	var spawn := _nearest_army()
	_look_at(spawn.tile)
	_press("Send formation")
	await _until(func() -> bool: return not _march_texts().is_empty())
	assert_string_contains(_march_texts()[0], '{ "guard": 30 } to %s: there in' % spawn.id)
	await _until(func() -> bool: return _formation_texts()[0].ends_with("at home {  }"))


func test_lets_a_formation_guard_the_base() -> void:
	assert_string_contains(_text_of("%Garrison"), "no formation guards the base")
	var tick: CheckBox = (
		screen.get_node("%Formations").find_children("*", "CheckBox", true, false)[0]
	)
	tick.button_pressed = true
	await _until(func() -> bool: return _text_of("%Garrison").contains("is at home"))
	assert_true(tick.button_pressed)

	_press("Save guards")
	await _until(func() -> bool: return _text_of("%Garrison") == 'Garrison: { "guard": 5 }')
	assert_true(tick.button_pressed)
	tick.button_pressed = false
	await _until(func() -> bool: return _text_of("%Garrison").contains("no formation"))

	# The row shows what the server has, and not only what was pressed.
	var server: FourXFakeServer = screen.get("_fake")
	server.set_defending(0, true)
	await _until(func() -> bool: return tick.button_pressed)


func test_says_who_was_only_wounded() -> void:
	var report := FourXMarchReport.new()
	report.spawn_id = "camp"
	report.outcome = FourXMarch.LOST
	report.losses = {"guard": 5}
	assert_string_contains(_describe(report), 'lost { "guard": 5 }, beat')
	report.wounded = {"guard": 2}
	assert_string_contains(_describe(report), 'lost { "guard": 5 } (only wounded: { "guard": 2 })')


func test_calls_an_army_back() -> void:
	_look_at(_nearest_army().tile)
	_press("Send guards")
	await _until(func() -> bool: return not _march_texts().is_empty())
	_press("Call back")
	await _until(func() -> bool: return _text_of("%News").contains("back home with {"))
	assert_string_contains(_text_of("%Missing"), "30 guards at home")


func test_says_which_army_only_a_rally_can_fight() -> void:
	await _go_to_the_middle()
	for spawn: FourXMapSpawn in map.client.map.spawns_in(map.area()):
		if spawn.is_rally_only:
			_look_at(spawn.tile)
	assert_string_contains(_text_of("%Details"), "Only a rally can fight it")
	assert_string_contains(_text_of("%Missing"), "RALLY_REQUIRED")
	_press("Send guards")
	await _until(func() -> bool: return _text_of("%News").contains("RALLY_REQUIRED"))


func _describe(report: FourXMarchReport) -> String:
	return screen.call("_describe_report", report)


## One that the guards can beat.
func _nearest_army() -> FourXMapSpawn:
	var home := map.client.map.home()
	var nearest: FourXMapSpawn = null
	for spawn: FourXMapSpawn in map.client.map.spawns_in(map.area()):
		var is_nearer := (
			not nearest
			or home.position.distance_to(spawn.tile) < home.position.distance_to(nearest.tile)
		)
		if spawn.level == 1 and is_nearer:
			nearest = spawn
	assert_not_null(nearest)
	return nearest


## A place to gather from. Near the base there may be none.
func _find_node() -> FourXMapNode:
	await _go_to_the_middle()
	var nodes := map.client.map.nodes_in(map.area())
	assert_gt(nodes.size(), 0)
	return nodes[0]


func _look_at(tile: Vector2i) -> void:
	map.go_to(Rect2i(tile, Vector2i.ONE))
	_click(map.size / 2.0)


## Lets the fake server's time go on.
func _skip(seconds: float) -> void:
	var server: FourXFakeServer = screen.get("_fake")
	server.skip(seconds)


## How many fights for a node the inbox has.
func _fights() -> int:
	return (
		map
		. client
		. reports
		. all()
		. filter(func(report: FourXReport) -> bool: return report.kind == "march.attacked")
		. size()
	)


func _march_texts() -> Array[String]:
	return _texts_in("%Marches")


func _formation_texts() -> Array[String]:
	return _texts_in("%Formations")


func _texts_in(list_name: String) -> Array[String]:
	var texts: Array[String] = []
	for label: Label in screen.get_node(list_name).find_children("*", "Label", true, false):
		texts.append(label.text)
	return texts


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
