extends VBoxContainer
## The alliance of one player: founding one or asking to join, who is in it and who wants to be,
## what was written to all of them, what its ranks and titles pay, leading it and leaving it.

const AnnouncementBox := preload("announcement_box.gd")
const IdentityBox := preload("identity_box.gd")
const LeadingBox := preload("leading_box.gd")
const RewardBox := preload("reward_box.gd")

var _alliance: FourXAlliances

var _shown := _new_label()
var _name := LineEdit.new()
var _tag := LineEdit.new()
var _found := Button.new()
var _missing := _new_label()
var _leave := Button.new()
var _founding := HFlowContainer.new()

var _joining := HFlowContainer.new()
var _id := LineEdit.new()
var _look_up := Button.new()
var _ask := Button.new()
var _seen := _new_label()
var _cancel := Button.new()
var _asking := _new_label()
## What is missing to let somebody in, and to turn them away.
var _deciding := _new_label()
var _requests := VBoxContainer.new()
var _announcements: AnnouncementBox
var _identity: IdentityBox
var _leading: LeadingBox
var _rewards: RewardBox
## Whom and what `_requests` shows now, to make its buttons anew only when that changes.
var _shown_requests: PackedStringArray = []

## Gives an order for a button, see `_init`.
var _order: Callable


## `order` gives an order for a button and tells how it went:
## `func(button: Button, order: Callable) -> void`.
func _init(alliance: FourXAlliances, order: Callable) -> void:
	_alliance = alliance
	_order = order
	alliance.changed.connect(redraw)

	add_child(_shown)
	_rewards = RewardBox.new(alliance, order)
	add_child(_rewards)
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

	_id.placeholder_text = "Id of an alliance"
	_id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_look_up.text = "Look it up"
	_look_up.pressed.connect(order.bind(_look_up, _show_alliance))
	_ask.text = "Ask to join"
	_ask.pressed.connect(order.bind(_ask, _ask_to_join))
	for control: Control in [_id, _look_up, _ask]:
		_joining.add_child(control)
	add_child(_joining)
	add_child(_seen)
	_cancel.text = "Take the request back"
	_cancel.pressed.connect(order.bind(_cancel, alliance.cancel_request))
	add_child(_cancel)

	add_child(_asking)
	add_child(_deciding)
	add_child(_requests)
	_announcements = AnnouncementBox.new(alliance, order)
	add_child(_announcements)
	_identity = IdentityBox.new(alliance, order)
	add_child(_identity)
	_leading = LeadingBox.new(alliance, order)
	add_child(_leading)
	_leave.text = "Leave the alliance"
	_leave.pressed.connect(order.bind(_leave, alliance.leave))
	add_child(_leave)


## Asks the client again and shows the answers.
func redraw() -> void:
	var mine := _alliance.mine()
	_founding.visible = mine == null
	_joining.visible = mine == null
	_seen.visible = mine == null
	_cancel.visible = _alliance.asked() != ""
	_leave.visible = mine != null
	if mine:
		_shown.text = _describe(mine)
	else:
		_shown.text = "Waiting to be let in" if _alliance.asked() else "In no alliance"
	_ask.tooltip_text = _list(_alliance.missing_for_asking())
	_redraw_requests()
	_rewards.redraw()
	_announcements.redraw()
	_identity.redraw()
	_leading.redraw()
	_missing.text = ""
	if not mine and (_name.text or _tag.text):
		_missing.text = _list(_alliance.missing_for_founding(_name.text, _tag.text))


## Fills in the id that somebody has told the player.
func take_id(alliance_id: String) -> void:
	_id.text = alliance_id


func _redraw_requests() -> void:
	var requests := _alliance.requests()
	_asking.visible = _alliance.mine() != null and requests.is_empty()
	_asking.text = (
		"Nobody asks to join" if _alliance.are_requests_known() else "Reading who asks to join…"
	)
	_deciding.visible = not requests.is_empty()
	_deciding.text = (
		"To let in: %s\nTo turn away: %s"
		% [
			_list(_alliance.missing_for_approving()),
			"Nothing missing" if _alliance.can("approveRequests") else "Missing: a higher rank",
		]
	)
	var lines: PackedStringArray = []
	var shown: PackedStringArray = []
	for request: FourXJoinRequest in requests:
		# The name comes a moment after the request.
		var who := "%s, %s" % [request.name, request.avatar] if request.name else "Somebody"
		lines.append("%s asks to join" % who)
		shown.append(request.base_id + lines[-1])
	if shown == _shown_requests:
		return

	_shown_requests = shown
	for row: Node in _requests.get_children():
		row.queue_free()
	for index: int in requests.size():
		_requests.add_child(_new_request_row(lines[index], requests[index].base_id))


func _new_request_row(text: String, base_id: String) -> HFlowContainer:
	var row := HFlowContainer.new()
	var label := Label.new()
	label.text = text
	row.add_child(label)
	var orders: Dictionary[String, Callable] = {
		"Let in": _alliance.approve, "Turn away": _alliance.reject
	}
	for title: String in orders:
		var button := Button.new()
		button.text = title
		button.pressed.connect(_order.bind(button, orders[title].bind(base_id)))
		row.add_child(button)
	return row


func _show_alliance() -> FourXResult:
	var lookup := await _alliance.look_up(_id.text)
	_seen.text = _describe(lookup.alliance) if lookup.ok else ""
	return lookup


func _ask_to_join() -> FourXResult:
	return await _alliance.ask_to_join(_id.text)


func _give_name_and_tag() -> FourXResult:
	return await _alliance.found(_name.text, _tag.text)


func _describe(alliance: FourXAlliance) -> String:
	var lines: PackedStringArray = ["[%s] %s" % [alliance.tag, alliance.name]]
	if alliance.description:
		lines.append(alliance.description)
	for member: FourXAllianceMember in alliance.members:
		var role := "leads it" if member.base_id == alliance.leader_id else "is a member"
		for seat: String in [member.rank_id, member.title_id]:
			role += ", %s" % seat if seat else ""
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
			"ALREADY_IN_ALLIANCE":
				parts.append("leaving the other one")
			"BAD_REQUEST" when entry.needed > entry.available:
				parts.append("at most %d characters" % entry.available)
			"BAD_REQUEST":
				# An empty name, and that is an INVALID_NAME too.
				pass
			"NOT_PERMITTED":
				parts.append("a higher rank")
			"ALLIANCE_FULL", "RANK_FULL":
				parts.append("room for one more")
			"ALLIANCE_COOLDOWN":
				parts.append("%d seconds of patience" % entry.needed)
			_:
				parts.append(entry.reason)

	return "Nothing missing" if parts.is_empty() else "Missing: %s" % ", ".join(parts)


func _new_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
