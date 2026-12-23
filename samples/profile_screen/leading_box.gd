extends VBoxContainer
## What a leader does with their alliance: describing it, sending members away, handing it over and
## ending it. The buttons are there for every member, so you can see how the server refuses them.

var _alliance: FourXAlliances

var _description := TextEdit.new()
var _missing := Label.new()
var _members := VBoxContainer.new()
var _end := Button.new()
var _confirm := Button.new()
## What the alliance was when this was last drawn, to change only what is new.
var _shown_id := ""
var _shown_description := ""
var _shown_members: PackedStringArray = []

## Gives an order for a button, as in `alliance_box.gd`.
var _order: Callable


func _init(alliance: FourXAlliances, order: Callable) -> void:
	_alliance = alliance
	_order = order

	_description.placeholder_text = "What the alliance is about"
	_description.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_description.scroll_fit_content_height = true
	_description.text_changed.connect(redraw)
	add_child(_description)
	add_child(_missing)
	var describe := Button.new()
	describe.text = "Describe it like this"
	describe.pressed.connect(order.bind(describe, _describe))
	add_child(describe)
	add_child(_members)

	# The server ends it without a question, so the game has to ask.
	_end.text = "End the alliance…"
	_end.toggle_mode = true
	_end.toggled.connect(redraw.unbind(1))
	add_child(_end)
	_confirm.text = "Yes, end it for everybody"
	_confirm.pressed.connect(order.bind(_confirm, alliance.disband))
	add_child(_confirm)


## Asks the client again and shows the answers.
func redraw() -> void:
	var mine := _alliance.mine()
	visible = mine != null
	if not mine:
		_shown_id = ""
		return

	if mine.id != _shown_id:
		_end.set_pressed_no_signal(false)
	# What the player is writing stays, also when an answer comes in the meantime.
	var is_written := mine.id == _shown_id and _description.text != _shown_description
	if not is_written and _description.text != mine.description:
		_description.text = mine.description
	_shown_id = mine.id
	_shown_description = mine.description
	_confirm.visible = _end.button_pressed
	_missing.text = _list(_alliance.missing_for_describing(_description.text))
	_missing.visible = _missing.text != ""
	_redraw_members(mine)


func _redraw_members(mine: FourXAlliance) -> void:
	var others := mine.members.filter(
		func(member: FourXAllianceMember) -> bool: return not member.is_own
	)
	var shown: PackedStringArray = []
	for member: FourXAllianceMember in others:
		shown.append(member.base_id + member.name)
	if shown == _shown_members:
		return

	_shown_members = shown
	for row: Node in _members.get_children():
		row.queue_free()
	for member: FourXAllianceMember in others:
		_members.add_child(_new_row(member))


func _new_row(member: FourXAllianceMember) -> HFlowContainer:
	var row := HFlowContainer.new()
	var label := Label.new()
	label.text = member.name
	row.add_child(label)
	var orders: Dictionary[String, Callable] = {
		"Send away": _alliance.kick, "Hand over the lead": _alliance.hand_over_to
	}
	for title: String in orders:
		var button := Button.new()
		button.text = title
		button.pressed.connect(_order.bind(button, orders[title].bind(member.base_id)))
		row.add_child(button)
	return row


func _describe() -> FourXResult:
	return await _alliance.set_description(_description.text)


## Empty when nothing is missing.
func _list(missing: Array[FourXMissing]) -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in missing:
		match entry.reason:
			"NOT_PERMITTED":
				parts.append("the lead")
			"DESCRIPTION_TOO_LONG":
				parts.append("%d characters fewer" % (entry.needed - entry.available))
			_:
				parts.append(entry.reason)
	return "Missing: %s" % ", ".join(parts) if not parts.is_empty() else ""
