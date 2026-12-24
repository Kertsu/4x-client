extends GutTest
## The sample of the profile still works with the add-on as it is now. It plays in real time, like a
## person would.

const AnnouncementBox := preload("res://samples/profile_screen/announcement_box.gd")
const PlayerCard := preload("res://samples/profile_screen/player_card.gd")
const ProfileScreen := preload("res://samples/profile_screen/profile_screen.tscn")
const ScreenScript := preload("res://samples/profile_screen/profile_screen.gd")

const LONGEST_WAIT_SECONDS := 5.0
## The width of the narrowest screen, without the margins at its sides.
const ROOM_ON_A_PHONE := 480.0 - 2 * 16.0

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


func test_a_leader_changes_the_name_and_the_tag() -> void:
	await _let_the_other_one_in()
	var first := cards[0]._alliance._identity
	var second := cards[1]._alliance._identity
	await _until(
		func() -> bool: return first._name.text == "The Hall" and first._tag.text == "HALL"
	)
	assert_false(first._missing.visible)
	assert_eq(second._missing.text, "Missing: a higher rank")

	_type(first._tag, "TOOLONG")
	assert_eq(first._missing.text, "Missing: a tag of 2 to 4 characters")
	_type(first._name, "New Hall")
	_type(first._tag, "NEW")
	# Only a client that isn't just reading the alliance knows the wait after a change.
	await _until(func() -> bool: return not first._alliance._kept.reader.is_reading())
	_press(cards[0], "Change it for 5 gems")
	await _until(_shows.bind(cards[0], "[NEW] New Hall\nBase-"))
	await _until(func() -> bool: return cards[0]._others.text.contains("[NEW] Base-"))
	assert_eq(cards[0]._client.amount_of("gems"), 45)
	assert_lte(screen._players.get_combined_minimum_size().x, ROOM_ON_A_PHONE)
	_type(first._tag, "OLD")
	await _until(func() -> bool: return first._missing.text.ends_with("seconds of patience"))

	# The other member hears of it later, and what they are writing stays.
	_type(second._name, "Mine")
	for skip: int in 2:
		screen._skip.pressed.emit()
	await _until(_shows.bind(cards[1], "[NEW] New Hall\nBase-"))
	assert_eq([second._name.text, second._tag.text], ["Mine", "NEW"])
	_press(cards[1], "Leave the alliance")
	await _until(_shows.bind(cards[1], "In no alliance"))
	assert_eq([second._name.text, second._tag.text], ["", ""], "it isn't for the next one")


func test_a_leader_gives_a_rank_and_a_title() -> void:
	await _let_the_other_one_in()
	assert_string_contains(cards[1]._alliance._shown.text, "(you), recruit, is a member, novice")
	assert_eq(_tooltip_of(cards[0], "Title: quartermaster"), "Missing: at least the rank elder")
	_press(cards[0], "Title: quartermaster")
	await _until(_shows.bind(cards[0], "Refused: RANK_TOO_LOW"))
	_press(cards[0], "Rank: officer")
	await _until(_shows.bind(cards[0], "Rank: novice"))
	assert_eq(_tooltip_of(cards[0], "Title: quartermaster"), "")
	_press(cards[0], "Title: quartermaster")
	await _until(_shows.bind(cards[0], "Title: none"))
	assert_string_contains(cards[0]._alliance._shown.text, "is a member, officer, quartermaster")

	# The other one may let somebody in now. They hear of it within half a minute.
	_skip_until_heard()
	screen._add_request.pressed.emit()
	await _until(
		func() -> bool: return cards[1]._alliance._shown.text.contains("officer, quartermaster")
	)
	await _until(_shows.bind(cards[1], "Let in"))
	assert_eq(
		cards[1]._alliance._deciding.text,
		"To let in: Nothing missing\nTo turn away: Nothing missing"
	)
	_press(cards[1], "Let in")
	await _until(func() -> bool: return cards[1]._alliance._shown.text.contains("a member, novice"))


func test_claims_what_a_title_pays() -> void:
	await _let_the_other_one_in()
	assert_true(cards[1]._alliance._leading.visible)
	assert_string_contains(cards[1]._alliance._leading._describe_seats(), "5 gems every 30 seconds")
	var box := cards[1]._alliance._rewards
	assert_false(box._claim.visible)
	_press(cards[0], "Title: herald")
	await _until(_shows.bind(cards[0], "Title: none"))
	_skip_until_heard()
	await _until(func() -> bool: return box._claim.visible)
	# The list can be there before the base, which says how far the server has skipped.
	await _until(func() -> bool: return box._waiting.text.contains("5 gems for herald, for 2"))
	assert_lte(screen._players.get_combined_minimum_size().x, ROOM_ON_A_PHONE)

	# It stays without the alliance.
	_press(cards[1], "Leave the alliance")
	await _until(_shows.bind(cards[1], "In no alliance"))
	assert_true(box._claim.visible)
	_press(cards[1], "Claim it all")
	await _until(_shows.bind(cards[1], "Claimed 5 gems"))
	await _until(func() -> bool: return not box._claim.visible)


func test_one_player_helps_the_other_to_build() -> void:
	await _let_the_other_one_in()
	_press(cards[0], "Build a tower")
	await _until(_shows.bind(cards[0], "Your tower 1 is done in"))
	assert_eq(_tooltip_of(cards[0], "Ask for help with it"), "")
	_press(cards[0], "Ask for help with it")
	await _until(_shows.bind(cards[0], "You: tower 1"))
	assert_eq(_tooltip_of(cards[0], "Help"), "Missing: somebody else")
	assert_eq(_tooltip_of(cards[0], "Ask for help with it"), "Missing: nothing, you have asked")

	_skip_until_heard()
	await _until(func() -> bool: return cards[1]._help._rows.size() == 1)
	assert_string_contains(_request_of(cards[1]), ": tower 1, ")
	assert_string_contains(_request_of(cards[1]), "0 of 3 helped")
	assert_lte(screen._players.get_combined_minimum_size().x, ROOM_ON_A_PHONE)
	_press(cards[1], "Help")
	await _until(func() -> bool: return _request_of(cards[1]).contains("1 of 3 helped"))
	assert_eq(_tooltip_of(cards[1], "Help"), "Missing: another member, you have helped")

	# It takes 90 seconds, and 75 with the help. The buttons above have skipped 40 of them.
	_skip_until_heard()
	await _until(func() -> bool: return not cards[0]._help._ask.visible)
	assert_eq(cards[0]._help._rows.size(), 0)


func test_says_what_a_member_lacks() -> void:
	await _let_the_other_one_in()
	assert_true(_shows(cards[1], "Rank novice\nRank elder, may approveRequests\nRank officer, at"))
	screen._add_request.pressed.emit()
	await _until(_shows.bind(cards[0], "Let in"))
	_skip_until_heard()
	await _until(_shows.bind(cards[1], "Let in"))
	assert_eq(
		cards[1]._alliance._deciding.text,
		"To let in: Missing: a higher rank\nTo turn away: Missing: a higher rank"
	)
	_press(cards[0], "Let in")
	await _until(func() -> bool: return cards[0]._alliance._shown.text.count("is a member") == 2)
	_skip_until_heard()
	var second := cards[1]._alliance._leading
	await _until(func() -> bool: return second._members.get_child_count() == 2)
	assert_eq(_tooltip_of(cards[1], "Send away", 1), "Missing: a higher rank")
	assert_eq(_tooltip_of(cards[1], "Hand over the lead"), "Missing: the lead")
	assert_eq(_tooltip_of(cards[0], "Hand over the lead"), "")

	# Nothing about the others changes with it.
	_press(cards[0], "Rank: officer")
	await _until(_shows.bind(cards[0], "Done"))
	_skip_until_heard()
	await _until(func() -> bool: return _tooltip_of(cards[1], "Send away", 1) == "")


func test_tells_everybody_in_the_alliance() -> void:
	await _let_the_other_one_in()
	var first := cards[0]._alliance._announcements
	var second := cards[1]._alliance._announcements
	await _until(_shows.bind(cards[1], "Nobody has told anything yet"))
	assert_eq([first._missing.visible, second._missing.text], [false, "Missing: a higher rank"])
	_write(first, "a".repeat(503))
	assert_eq(first._missing.text, "Missing: 3 characters fewer")

	# One word, as long as it can be, of the widest letters and with BBCode in it.
	var text := "[b]" + "W".repeat(497)
	_write(first, text)
	_press(cards[0], "Tell everybody")
	await _until(func() -> bool: return first._shown[0].ends_with(text))
	assert_string_contains(first._shown[0], "(you)")
	await _until(func() -> bool: return first._text.text == "")
	assert_string_contains(first._missing.text, "seconds of patience")
	_skip_until_heard()
	await _until(func() -> bool: return second._shown[0].ends_with(text))
	assert_false(second._shown[0].contains("(you)"))
	await wait_process_frames(2)
	assert_true(second._announcements.get_child(0) is Label)
	assert_gt(second._announcements.size.y, 100.0, "it takes several lines")
	assert_lte(screen._players.get_combined_minimum_size().x, ROOM_ON_A_PHONE)

	_write(second, "Me too")
	_press(cards[1], "Tell everybody")
	await _until(_shows.bind(cards[1], "Refused: NOT_PERMITTED"))
	assert_eq(second._text.text, "Me too")


func test_shows_older_announcements() -> void:
	await _let_the_other_one_in()
	var box := cards[0]._alliance._announcements
	assert_false(box._older.visible)
	var leader := cards[0].find_alliance().leader_id
	for number: int in range(1, 31):
		screen._fake.skip(60)
		screen._fake.add_announcement(leader, "Number %d" % number)
	await _until(func() -> bool: return box._older.visible)
	assert_eq(box._shown.size(), 20)
	_press(cards[0], "Show older ones")
	await _until(func() -> bool: return box._shown.size() == 30)
	assert_string_contains(box._shown[-1], "Number 1")
	assert_false(box._older.visible)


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


func _request_of(card: PlayerCard) -> String:
	var row: Node = card._help._requests.get_child(0)
	return str(row.get_child(0).get("text"))


func _write(box: AnnouncementBox, text: String) -> void:
	box._text.text = text
	box._text.text_changed.emit()


## Whether anything in the card starts with `text`.
func _shows(card: PlayerCard, text: String) -> bool:
	for control: Control in card.find_children("*", "Control", true, false):
		if (control is Label or control is Button) and str(control.get("text")).begins_with(text):
			return true
	return false


## Of the button of the member at `index`.
func _tooltip_of(card: PlayerCard, text: String, index: int = 0) -> String:
	var found: Array[String] = []
	for button: Button in card.find_children("*", "Button", true, false):
		if button.text == text and not button.get_parent().is_queued_for_deletion():
			found.append(button.tooltip_text)

	assert_gt(found.size(), index, "There is no button %s." % text)
	return found[index] if index < found.size() else ""


func _press(card: PlayerCard, text: String) -> void:
	for button: Button in card.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return

	fail_test("There is no button %s." % text)
