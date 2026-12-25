extends VBoxContainer
## One chat: what everybody has written there, and a field to write something. It is closed at
## first, because a chat is read for as long as somebody asks about it.
##
## The button to send also works while something is missing, so you can see how the server refuses
## it.

signal told(text: String)

const Wording := preload("wording.gd")

const HEIGHT := 160
const AUTHOR_OPACITY := 0.6

var _client: FourXClient
var _kind: String

var _title := Label.new()
var _open := Button.new()
var _older := Button.new()
## Everything but the title. It is there while the chat is open.
var _content := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _messages := VBoxContainer.new()
var _text := LineEdit.new()
var _send := Button.new()
var _missing := _new_label("")
## The ids of the first and the last message that `_messages` shows, to make its labels anew only
## when these change.
var _shown: Array[String] = []
## Whether something new is at the end, and not only older ones at the top.
var _goes_to_end := false


func _init(client: FourXClient, kind: String) -> void:
	_client = client
	_kind = kind

	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_older.text = "Older ones"
	_older.pressed.connect(_on_older_pressed)
	var top := HBoxContainer.new()
	top.add_child(_title)
	top.add_child(_older)
	top.add_child(_open)
	_open.text = "Open"
	_open.pressed.connect(_on_open_pressed)

	_messages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = HEIGHT
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_messages)
	_scroll.get_v_scroll_bar().changed.connect(_on_length_changed)

	_text.placeholder_text = "Say something"
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.text_submitted.connect(_on_send_pressed.unbind(1))
	_send.text = "Send"
	_send.pressed.connect(_on_send_pressed)
	var bottom := HBoxContainer.new()
	bottom.add_child(_text)
	bottom.add_child(_send)

	for part: Control in [_scroll, bottom, _missing]:
		_content.add_child(part)
	add_child(top)
	add_child(_content)
	_content.hide()
	_older.hide()


## Asks the client again and shows the answers.
func redraw() -> void:
	var chat := _client.chat
	visible = chat.is_open(_kind)
	if not visible:
		return
	if not _content.visible:
		_title.text = Wording.CHATS[_kind]
		return

	_title.text = Wording.chat(_client, _kind)
	_older.visible = chat.has_older_messages(_kind)
	# An empty field says for itself what is missing.
	var missing := chat.missing_for_posting(_kind, _text.text).filter(
		func(entry: FourXMissing) -> bool:
			return entry.reason != "INVALID_CHAT_TEXT" or _text.text != ""
	)
	_missing.text = Wording.missing(missing)
	_missing.visible = not missing.is_empty()
	_show(chat.messages(_kind))


func _show(messages: Array[FourXChatMessage]) -> void:
	var ends: Array[String] = []
	if not messages.is_empty():
		ends = [messages[0].id, messages[-1].id]
	if ends == _shown:
		return

	_goes_to_end = ends.is_empty() or _shown.is_empty() or ends[1] != _shown[1]
	_shown = ends
	for label: Node in _messages.get_children():
		label.queue_free()
	for message: FourXChatMessage in messages:
		# A label each, so that a name or a text with characters that turn the direction of writing
		# around can't do that to the other.
		var author := _new_label(Wording.chat_author(message))
		author.modulate.a = AUTHOR_OPACITY
		_messages.add_child(author)
		_messages.add_child(_new_label(message.text))


## Comes once the labels have their places.
func _on_length_changed() -> void:
	if _goes_to_end:
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _on_open_pressed() -> void:
	_content.visible = not _content.visible
	_open.text = "Close" if _content.visible else "Open"
	_older.hide()
	redraw()


func _on_send_pressed() -> void:
	# The key to send isn't disabled with the button.
	if _send.disabled:
		return

	var text := _text.text
	_send.disabled = true
	var result := await _client.chat.post(_kind, text)
	_send.disabled = false
	if not result.ok:
		told.emit("Send: %s" % result.reason)
	elif _text.text == text:
		# What the player has gone on writing stays.
		_text.text = ""


func _on_older_pressed() -> void:
	_older.disabled = true
	var result := await _client.chat.older_messages(_kind)
	_older.disabled = false
	if not result.ok:
		told.emit("Older ones: %s" % result.reason)


## A plain label, because the text is another player's: with BBCode, they could write into this
## screen. A word that is longer than a line goes on in the next.
func _new_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
