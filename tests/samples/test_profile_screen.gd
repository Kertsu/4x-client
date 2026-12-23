extends GutTest
## The sample of the profile still works with the add-on as it is now. It plays in real time, like a
## person would.

const PlayerCard := preload("res://samples/profile_screen/player_card.gd")
const ProfileScreen := preload("res://samples/profile_screen/profile_screen.tscn")
const ScreenScript := preload("res://samples/profile_screen/profile_screen.gd")

const LONGEST_WAIT_SECONDS := 5.0

var cards: Array[PlayerCard]


func before_each() -> void:
	var screen: ScreenScript = ProfileScreen.instantiate()
	add_child_autofree(screen)
	cards = screen._cards
	await _until(
		func() -> bool: return cards.size() == 2 and cards.all(_shows.bind("Use laurel-frame (1)"))
	)


func test_two_players_want_the_same_name() -> void:
	_type_name(cards[0], "Rex")
	_press(cards[0], "Rename for 10 gems")
	await _until(_shows.bind(cards[0], "Rex\nrecruit"))
	await _until(_shows.bind(cards[0], "On the map: Base"))
	await _until(func() -> bool: return cards[0]._others.text.contains("Rex, recruit"))

	_type_name(cards[1], "rEX")
	assert_true(_shows(cards[1], "Nothing missing"))
	_press(cards[1], "Rename for 10 gems")
	await _until(_shows.bind(cards[1], "Refused: NAME_TAKEN"))


func test_says_what_is_missing_for_a_name() -> void:
	_type_name(cards[0], "Al")
	assert_true(_shows(cards[0], "Missing: at least 3 letters"))
	_type_name(cards[0], "Albert the Great and Wise")
	assert_true(_shows(cards[0], "Missing: at most 16 letters"))
	_type_name(cards[0], "Al.")
	assert_true(_shows(cards[0], "Missing: only letters, digits, spaces, _ and -"))


func test_an_item_unlocks_a_picture_to_put_on() -> void:
	_press(cards[1], "veteran (locked)")
	await _until(_shows.bind(cards[1], "Refused: COSMETIC_LOCKED"))
	_press(cards[1], "Use veteran-avatar (1)")
	await _until(_shows.bind(cards[1], "Done"))
	_press(cards[1], "veteran")
	await _until(func() -> bool: return cards[1]._shown.text.contains("veteran, no frame"))
	assert_true(_shows(cards[0], "veteran (locked)"))


func _until(is_so: Callable) -> void:
	var has_come: bool = await wait_until(is_so, LONGEST_WAIT_SECONDS)
	assert_true(has_come)


func _type_name(card: PlayerCard, text: String) -> void:
	card._name.text = text
	card._name.text_changed.emit(text)


## Whether anything in the card starts with `text`.
func _shows(card: PlayerCard, text: String) -> bool:
	for control: Control in card.find_children("*", "Control", true, false):
		if (control is Label or control is Button) and str(control.get("text")).begins_with(text):
			return true
	return false


func _press(card: PlayerCard, text: String) -> void:
	for button: Button in card.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return

	fail_test("There is no button %s." % text)
