extends "../support/client_test.gd"
## The box of the base sample for one chat, where the clock of a test is needed.

const ChangedPack := preload("../support/changed_pack.gd")
const ChatBox := preload("res://samples/base_screen/chat_box.gd")

var ada: String


func before_each() -> void:
	super()
	await client.sign_in()
	ada = server.add_player("Ada")


func test_a_closed_box_reads_nothing() -> void:
	line.sent.clear()
	var box := ChatBox.new(client, FourXChat.WORLD)
	add_child_autofree(box)
	_play(box, 10)
	assert_eq(line.sent.size(), 0)


## Both lists are the messages 1 and 2 of their chat.
func test_shows_the_messages_of_another_alliance() -> void:
	_move_to("The Hall", ["hall 1", "hall 2"])
	var box := _open(FourXChat.ALLIANCE)
	_play(box, 1)
	assert_string_contains(_texts_of(box), "hall 2")
	_move_to("The Den", ["den 1", "den 2"])
	_play(box, 5)
	assert_string_contains(_texts_of(box), "den 1")
	assert_string_contains(_texts_of(box), "den 2")
	assert_false(_texts_of(box).contains("hall"))


func test_never_tells_a_member_that_they_are_in_no_alliance() -> void:
	_move_to("The Hall", ["hall 1"])
	server.answer_delay_seconds = 0.3
	var box := _open(FourXChat.ALLIANCE)
	for step: int in 12:
		assert_false(box._title.text.contains("you are in none"))
		_play(box, 0.25)
	assert_eq(box._title.text, "Alliance")


func test_a_message_is_sent_once() -> void:
	server.update_pack(
		ChangedPack.new(PACK_FOLDER, {"chat.json": {"world": {"postIntervalSeconds": 0}}})
	)
	server.answer_delay_seconds = 0.5
	var box := _open(FourXChat.WORLD)
	box._text.text = "Hi"
	for time: int in 2:
		box._text.text_submitted.emit("Hi")
	_play(box, 5)
	assert_eq(client.chat.messages(FourXChat.WORLD).size(), 1)


func _open(kind: String) -> ChatBox:
	var box := ChatBox.new(client, kind)
	add_child_autofree(box)
	box._on_open_pressed()
	return box


## Ada founds an alliance, writes there and takes the player in.
func _move_to(alliance_name: String, texts: Array[String]) -> void:
	var alliance_id := server.add_alliance(ada, alliance_name, alliance_name.right(3).to_upper())
	for text: String in texts:
		server.add_chat_message(ada, FourXChat.ALLIANCE, text)
	server.set_alliance(sessions.find_session("line").base_id, alliance_id)


func _play(box: ChatBox, seconds: float) -> void:
	for step: int in ceili(seconds * 4):
		box.redraw()
		clock.advance(0.25)


func _texts_of(box: ChatBox) -> String:
	var texts: PackedStringArray = []
	for label: Label in box._messages.get_children():
		if not label.is_queued_for_deletion():
			texts.append(label.text)
	return "\n".join(texts)
