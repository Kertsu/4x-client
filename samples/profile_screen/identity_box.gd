extends VBoxContainer
## Another name and another tag for an alliance. The button is there for every member, so you can
## see how the server refuses them.

var _alliance: FourXAlliances

var _name := LineEdit.new()
var _tag := LineEdit.new()
var _change := Button.new()
var _missing := Label.new()
## What the alliance was when this was last drawn, to change only what is new.
var _shown_id := ""
var _shown_name := ""
var _shown_tag := ""


## `order` gives an order for a button, as in `alliance_box.gd`.
func _init(alliance: FourXAlliances, order: Callable) -> void:
	_alliance = alliance

	_name.placeholder_text = "Another name for it"
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag.placeholder_text = "Another tag"
	_change.pressed.connect(order.bind(_change, _give_name_and_tag))
	var line := HFlowContainer.new()
	for field: LineEdit in [_name, _tag]:
		field.text_changed.connect(redraw.unbind(1))
		line.add_child(field)
	line.add_child(_change)
	add_child(line)
	_missing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_missing)


## Asks the client again and shows the answers.
func redraw() -> void:
	var mine := _alliance.mine()
	visible = mine != null
	_change.text = "Change it for %d gems" % _alliance.identity_cost().resources["gems"]
	var name_now := mine.name if mine else ""
	var tag_now := mine.tag if mine else ""
	var id_now := mine.id if mine else ""
	# What the player is writing stays, also when an answer comes in the meantime.
	var is_another := id_now != _shown_id
	if _name.text != name_now and (is_another or _name.text == _shown_name):
		_name.text = name_now
	if _tag.text != tag_now and (is_another or _tag.text == _shown_tag):
		_tag.text = tag_now
	_shown_id = id_now
	_shown_name = name_now
	_shown_tag = tag_now
	_missing.text = _list(_alliance.missing_for_identity(_name.text, _tag.text))
	_missing.visible = _missing.text != ""


func _give_name_and_tag() -> FourXResult:
	return await _alliance.change_identity(_name.text, _tag.text)


## Empty when nothing is missing.
func _list(missing: Array[FourXMissing]) -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in missing:
		match entry.reason:
			"NOT_PERMITTED":
				parts.append("a higher rank")
			"INVALID_NAME":
				parts.append("a name")
			"INVALID_TAG" when entry.needed != entry.available:
				parts.append("a tag of 2 to 4 characters")
			"INVALID_TAG":
				parts.append("only letters and digits in the tag")
			"IDENTITY_COOLDOWN":
				parts.append("%d seconds of patience" % entry.needed)
			"INSUFFICIENT_RESOURCES":
				parts.append("%d more %s" % [entry.needed - entry.available, entry.id])
			_:
				parts.append(entry.reason)
	return "Missing: %s" % ", ".join(parts) if not parts.is_empty() else ""
