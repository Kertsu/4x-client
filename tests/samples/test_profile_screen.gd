extends GutTest
## The sample of the profile still works with the add-on as it is now. It plays in real time, like a
## person would.

const PlayerCard := preload("res://samples/profile_screen/player_card.gd")
const ProfileScreen := preload("res://samples/profile_screen/profile_screen.tscn")
const ScreenScript := preload("res://samples/profile_screen/profile_screen.gd")

const LONGEST_WAIT_SECONDS := 5.0

var screen: ScreenScript
var cards: Array[PlayerCard]


func before_each() -> void:
	screen = ProfileScreen.instantiate()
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


func test_founds_an_alliance_and_shows_its_members() -> void:
	assert_true(_shows(cards[0], "In no alliance"))
	_type(cards[0]._alliance._tag, "A")
	assert_true(_shows(cards[0], "Missing: a name, a tag of at least 2 characters"))
	_type(cards[0]._alliance._name, "The Hall")
	_type(cards[0]._alliance._tag, "HALL")
	assert_true(_shows(cards[0], "Nothing missing"))
	_press(cards[0], "Found")
	await _until(_shows.bind(cards[0], "[HALL] The Hall\nBase-"))
	await _until(func() -> bool: return cards[1]._others.text.contains("[HALL] Base-"))

	assert_string_contains(cards[0]._alliance._shown.text, "(you), recruit, leads it")

	await _until(_shows.bind(cards[0], "Nobody asks to join"))
	screen._add_request.pressed.emit()
	await _until(_shows.bind(cards[0], "Base-"))
	await _until(_shows.bind(cards[0], "Let in"))
	_press(cards[0], "Let in")
	await _until(func() -> bool: return cards[0]._alliance._shown.text.contains("is a member"))
	await _until(func() -> bool: return cards[0]._others.text.contains("(ally)"))
	assert_false(cards[1]._others.text.contains("(ally)"))

	_type(cards[1]._alliance._name, "the hall")
	_type(cards[1]._alliance._tag, "TWO")
	_press(cards[1], "Found")
	await _until(_shows.bind(cards[1], "Refused: NAME_TAKEN"))

	_press(cards[0], "Leave the alliance")
	await _until(_shows.bind(cards[0], "In no alliance"))
	await _until(func() -> bool: return cards[0]._alliance._missing.text.contains("of patience"))


func test_the_other_player_asks_and_is_let_in() -> void:
	_type(cards[0]._alliance._name, "The Hall")
	_type(cards[0]._alliance._tag, "HALL")
	_press(cards[0], "Found")
	await _until(_shows.bind(cards[0], "[HALL] The Hall\nBase-"))

	screen._share_ids.pressed.emit()
	_press(cards[1], "Look it up")
	await _until(_shows.bind(cards[1], "[HALL] The Hall\nBase-"))
	_press(cards[1], "Ask to join")
	await _until(_shows.bind(cards[1], "Waiting to be let in"))
	# Each of them would hear of the other within 10 seconds. This is faster.
	screen._skip.pressed.emit()
	var is_seen := func() -> bool:
		return cards[0]._alliance._shown_requests.size() == 1 and _asks(cards[0], ", recruit asks")
	await _until(is_seen)
	_press(cards[0], "Turn away")
	await _until(_shows.bind(cards[0], "Done"))
	screen._skip.pressed.emit()
	await _until(_shows.bind(cards[1], "In no alliance"))

	_press(cards[1], "Ask to join")
	await _until(_shows.bind(cards[1], "Waiting to be let in"))
	screen._skip.pressed.emit()
	await _until(is_seen)
	_press(cards[0], "Let in")
	await _until(func() -> bool: return cards[0]._alliance._shown.text.contains("is a member"))
	screen._skip.pressed.emit()
	await _until(
		func() -> bool:
			return cards[1]._alliance._shown.text.contains("(you), recruit, is a member")
	)
	await _until(func() -> bool: return cards[1]._others.text.contains("(ally)"))


func test_a_leader_describes_hands_over_sends_away_and_ends_it() -> void:
	await _let_the_other_one_in()
	var leading := cards[0]._alliance._leading
	leading._description.text = "a".repeat(503)
	leading._description.text_changed.emit()
	assert_true(_shows(cards[0], "Missing: 3 characters fewer"))
	leading._description.text = "We meet at eight.\nBring wood."
	leading._description.text_changed.emit()
	assert_false(leading._missing.visible)
	_press(cards[0], "Describe it like this")
	await _until(_shows.bind(cards[0], "[HALL] The Hall\nWe meet at eight.\nBring wood.\nBase-"))

	assert_eq(cards[1]._alliance._leading._missing.text, "Missing: the lead")
	_press(cards[0], "Hand over the lead")
	await _until(func() -> bool: return leading._missing.text == "Missing: the lead")
	_press(cards[0], "Send away")
	await _until(_shows.bind(cards[0], "Refused: NOT_PERMITTED"))

	# The other one hears of it within half a minute. This is faster.
	_skip_until_heard()
	var second := cards[1]._alliance._leading
	await _until(func() -> bool: return not second._missing.visible)
	assert_eq(second._description.text, "We meet at eight.\nBring wood.")
	_press(cards[1], "Send away")
	await _until(func() -> bool: return second._shown_members.is_empty())
	_skip_until_heard()
	await _until(_shows.bind(cards[0], "In no alliance"))
	assert_false(leading.visible)

	assert_false(second._confirm.visible)
	second._end.button_pressed = true
	assert_true(second._confirm.visible)
	_press(cards[1], "Yes, end it for everybody")
	await _until(_shows.bind(cards[1], "In no alliance"))
	assert_false(second.visible)

	# The question is closed again for the next one.
	screen._skip.pressed.emit()
	_type(cards[1]._alliance._name, "Second")
	_type(cards[1]._alliance._tag, "TWO")
	_press(cards[1], "Found")
	await _until(_shows.bind(cards[1], "[TWO] Second\nBase-"))
	assert_true(second.visible)
	assert_false(second._confirm.visible)
	assert_eq(second._description.text, "")


func test_what_is_written_meanwhile_stays() -> void:
	_type(cards[0]._alliance._name, "The Hall")
	_type(cards[0]._alliance._tag, "HALL")
	_press(cards[0], "Found")
	await _until(_shows.bind(cards[0], "[HALL] The Hall\nBase-"))
	var field := cards[0]._alliance._leading._description
	field.text = "We meet"
	_press(cards[0], "Describe it like this")
	field.text = "We meet at eight"
	await _until(_shows.bind(cards[0], "[HALL] The Hall\nWe meet\nBase-"))

	assert_eq(field.text, "We meet at eight")


func _let_the_other_one_in() -> void:
	_type(cards[0]._alliance._name, "The Hall")
	_type(cards[0]._alliance._tag, "HALL")
	_press(cards[0], "Found")
	await _until(_shows.bind(cards[0], "[HALL] The Hall\nBase-"))
	screen._share_ids.pressed.emit()
	_press(cards[1], "Ask to join")
	await _until(_shows.bind(cards[1], "Waiting to be let in"))
	screen._skip.pressed.emit()
	await _until(func() -> bool: return cards[0]._alliance._shown_requests.size() == 1)
	_press(cards[0], "Let in")
	await _until(func() -> bool: return cards[0]._alliance._shown.text.contains("is a member"))
	screen._skip.pressed.emit()
	await _until(_shows.bind(cards[1], "[HALL] The Hall\nBase-"))


## The button skips 20 seconds.
func _skip_until_heard() -> void:
	for step: int in 2:
		screen._skip.pressed.emit()


func _asks(card: PlayerCard, text: String) -> bool:
	return card._alliance._shown_requests[0].contains(text)


func _until(is_so: Callable) -> void:
	var has_come: bool = await wait_until(is_so, LONGEST_WAIT_SECONDS)
	assert_true(has_come)


func _type_name(card: PlayerCard, text: String) -> void:
	_type(card._name, text)


func _type(field: LineEdit, text: String) -> void:
	field.text = text
	field.text_changed.emit(text)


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
