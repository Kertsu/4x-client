extends GutTest
## The sample still works with the add-on as it is now. It plays in real time, like a person would.

const BaseScreen := preload("res://samples/base_screen/base_screen.tscn")

const LONGEST_WAIT_SECONDS := 5.0

var screen: Node


func before_each() -> void:
	screen = BaseScreen.instantiate()
	add_child_autofree(screen)


func test_starts_on_the_fake_server_and_upgrades_a_building() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_eq(_text_of("%Jobs"), "nothing")

	_press("Upgrade")
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("hall to level 2"))


func test_tells_why_an_order_is_refused() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")

	_press("Train")
	await _until(func() -> bool: return _text_of("%News").contains("TRAINING_BUILDING_NOT_BUILT"))


func _until(is_so: Callable) -> void:
	var has_come: bool = await wait_until(is_so, LONGEST_WAIT_SECONDS)
	assert_true(has_come)


func _text_of(label_name: String) -> String:
	var label: Label = screen.get_node(label_name)
	return label.text


## Presses the first button that says `text`.
func _press(text: String) -> void:
	for button: Button in screen.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return

	fail_test("There is no button %s." % text)
