extends VBoxContainer
## What the members of an alliance have written to everybody in it, and writing something. The
## button is there for every member, so you can see how the server refuses them.

const MS_PER_SECOND := 1000

var _alliance: FourXAlliances

var _text := TextEdit.new()
var _missing := _new_label()
var _announcements := VBoxContainer.new()
var _older := Button.new()
## What `_announcements` shows now, to make its labels anew only when that changes.
var _shown: PackedStringArray = []


## `order` gives an order for a button, as in `alliance_box.gd`.
func _init(alliance: FourXAlliances, order: Callable) -> void:
	_alliance = alliance

	_text.placeholder_text = "Something to tell everybody"
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.scroll_fit_content_height = true
	_text.text_changed.connect(redraw)
	add_child(_text)
	add_child(_missing)
	var announce := Button.new()
	announce.text = "Tell everybody"
	announce.pressed.connect(order.bind(announce, _announce))
	add_child(announce)
	add_child(_announcements)
	_older.text = "Show older ones"
	_older.pressed.connect(order.bind(_older, alliance.older_announcements))
	add_child(_older)


## Asks the client again and shows the answers.
func redraw() -> void:
	visible = _alliance.mine() != null
	if not visible:
		_text.text = ""

	_missing.text = _list(_alliance.missing_for_announcing(_text.text))
	_missing.visible = _missing.text != ""
	_older.visible = _alliance.has_older_announcements()
	var lines: PackedStringArray = []
	for announcement: FourXAnnouncement in _alliance.announcements():
		lines.append(_describe(announcement))
	if lines.is_empty() and _alliance.are_announcements_known():
		lines.append("Nobody has told anything yet")
	if lines == _shown:
		return

	_shown = lines
	for label: Node in _announcements.get_children():
		label.queue_free()
	for line: String in lines:
		var label := _new_label()
		label.text = line
		_announcements.add_child(label)


func _announce() -> FourXResult:
	var text := _text.text
	var result := await _alliance.announce(text)
	# What the player has gone on writing stays.
	if result.ok and _text.text == text:
		_text.text = ""
	return result


func _describe(announcement: FourXAnnouncement) -> String:
	var date := Time.get_datetime_string_from_unix_time(
		announcement.posted_ms / MS_PER_SECOND, true
	)
	# The name of somebody who has left comes a moment later.
	var author := announcement.author_name if announcement.author_name else "Somebody"
	var you := " (you)" if announcement.is_own else ""
	return "%s%s, %s: %s" % [author, you, date, announcement.text]


## Empty when nothing is missing, or while nobody has written anything.
func _list(missing: Array[FourXMissing]) -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in missing:
		match entry.reason:
			"NOT_PERMITTED":
				parts.append("a higher rank")
			"INVALID_ANNOUNCEMENT_TEXT":
				# There is a text field, so everybody sees that.
				pass
			"ANNOUNCEMENT_TOO_LONG":
				parts.append("%d characters fewer" % (entry.needed - entry.available))
			"ANNOUNCEMENT_RATE_LIMITED":
				parts.append("%d seconds of patience" % entry.needed)
			_:
				parts.append(entry.reason)
	return "Missing: %s" % ", ".join(parts) if not parts.is_empty() else ""


## A plain label, because the text is another player's: with BBCode, they could write into this
## screen. A word that is longer than a line goes on in the next.
func _new_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
