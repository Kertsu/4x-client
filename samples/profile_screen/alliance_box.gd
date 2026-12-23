extends VBoxContainer
## The alliance of one player: founding one, who is in it, and leaving it.

var _alliance: FourXAlliances

var _shown := _new_label()
var _name := LineEdit.new()
var _tag := LineEdit.new()
var _found := Button.new()
var _missing := _new_label()
var _leave := Button.new()
var _founding := HFlowContainer.new()


## `order` gives an order for a button and tells how it went:
## `func(button: Button, order: Callable) -> void`.
func _init(alliance: FourXAlliances, order: Callable) -> void:
	_alliance = alliance
	alliance.changed.connect(redraw)

	add_child(_shown)
	_name.placeholder_text = "Name of an alliance"
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_changed.connect(redraw.unbind(1))
	_tag.placeholder_text = "Tag"
	_tag.text_changed.connect(redraw.unbind(1))
	_found.text = "Found"
	_found.pressed.connect(order.bind(_found, _give_name_and_tag))
	for control: Control in [_name, _tag, _found]:
		_founding.add_child(control)
	add_child(_founding)
	add_child(_missing)
	_leave.text = "Leave the alliance"
	_leave.pressed.connect(order.bind(_leave, alliance.leave))
	add_child(_leave)


## Asks the client again and shows the answers.
func redraw() -> void:
	var mine := _alliance.mine()
	_founding.visible = mine == null
	_leave.visible = mine != null
	_shown.text = _describe(mine) if mine else "In no alliance"
	_missing.text = ""
	if not mine and (_name.text or _tag.text):
		_missing.text = _list(_alliance.missing_for_founding(_name.text, _tag.text))


func _give_name_and_tag() -> FourXResult:
	return await _alliance.found(_name.text, _tag.text)


func _describe(alliance: FourXAlliance) -> String:
	var lines: PackedStringArray = ["[%s] %s" % [alliance.tag, alliance.name]]
	if alliance.description:
		lines.append(alliance.description)
	for member: FourXAllianceMember in alliance.members:
		var role := "leads it" if member.base_id == alliance.leader_id else "is a member"
		var you := " (you)" if member.is_own else ""
		lines.append("%s%s, %s, %s" % [member.name, you, member.avatar, role])
	return "\n".join(lines)


func _list(missing: Array[FourXMissing]) -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in missing:
		match entry.reason:
			"INVALID_NAME":
				parts.append("a name")
			"INVALID_TAG" when entry.needed < entry.available:
				parts.append("a tag of at least %d characters" % entry.available)
			"INVALID_TAG" when entry.needed > entry.available:
				parts.append("a tag of at most %d characters" % entry.available)
			"INVALID_TAG":
				parts.append("only letters and digits in the tag")
			"BAD_REQUEST" when entry.needed > entry.available:
				parts.append("at most %d characters" % entry.available)
			"BAD_REQUEST":
				# An empty name, and that is an INVALID_NAME too.
				pass
			"ALLIANCE_COOLDOWN":
				parts.append("%d seconds of patience" % entry.needed)
			_:
				parts.append(entry.reason)

	return "Nothing missing" if parts.is_empty() else "Missing: %s" % ", ".join(parts)


func _new_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
