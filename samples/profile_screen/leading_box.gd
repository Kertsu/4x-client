extends VBoxContainer
## What a leader does with their alliance: describing it, sending members away, giving them ranks
## and titles, handing it over and ending it. The buttons are there for every member, so you can see
## how the server refuses them.

const RewardBox := preload("reward_box.gd")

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


## Something that can be done with a member, and what is missing for it.
class Choice:
	extends RefCounted
	var text: String
	var order: Callable
	var missing: String

	func _init(words: String, to_call: Callable, lacking: String) -> void:
		text = words
		order = to_call
		missing = lacking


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
	var seats := Label.new()
	seats.text = _describe_seats()
	seats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(seats)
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
		shown.append("|".join([member.base_id, member.name, member.rank_id, member.title_id]))
		# What is missing also changes with the player's own rank.
		for each: Choice in _choices_for(member):
			shown.append(each.missing)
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
	for choice: Choice in _choices_for(member):
		var button := Button.new()
		button.text = choice.text
		button.tooltip_text = choice.missing
		button.pressed.connect(_order.bind(button, choice.order))
		row.add_child(button)
	return row


## A button for each thing that can be done with a member, except giving them what they have.
func _choices_for(member: FourXAllianceMember) -> Array[Choice]:
	var id := member.base_id
	var for_kicking := _list(_alliance.missing_for_kicking(id), "a higher rank")
	var is_led_by_another := _alliance.is_ally(_alliance.mine().leader_id)
	var for_handing_over := "Missing: the lead" if is_led_by_another else ""
	var choices: Array[Choice] = [
		Choice.new("Send away", _alliance.kick.bind(id), for_kicking),
		Choice.new("Hand over the lead", _alliance.hand_over_to.bind(id), for_handing_over),
	]
	for rank_id: String in _alliance.rank_ids():
		if rank_id != member.rank_id:
			var missing := _list(_alliance.missing_for_rank(id, rank_id))
			var order := _alliance.set_rank.bind(id, rank_id)
			choices.append(Choice.new("Rank: %s" % rank_id, order, missing))
	for title_id: String in [""] + _alliance.title_ids():
		if title_id != member.title_id:
			var missing := _list(_alliance.missing_for_title(id, title_id))
			var order := _alliance.set_title.bind(id, title_id)
			var text := "Title: %s" % (title_id if title_id else "none")
			choices.append(Choice.new(text, order, missing))
	return choices


func _describe() -> FourXResult:
	return await _alliance.set_description(_description.text)


## What the pack says about the ranks and the titles.
func _describe_seats() -> String:
	var lines: PackedStringArray = []
	for rank_id: String in _alliance.rank_ids():
		var rank := _alliance.find_rank(rank_id)
		var most := ", at most %d" % rank.cap if rank.cap != rank.NO_CAP else ""
		var allowed := ", may %s" % ", ".join(rank.permissions) if rank.permissions else ""
		var pay := _describe_pay(rank.reward, rank.reward_interval_seconds)
		lines.append("Rank %s%s%s%s" % [rank_id, most, allowed, pay])
	for title_id: String in _alliance.title_ids():
		var title := _alliance.find_title(title_id)
		var lowest := ", from rank %s" % title.min_rank_id if title.min_rank_id else ""
		var pay := _describe_pay(title.reward, title.reward_interval_seconds)
		lines.append("Title %s, at most %d%s%s" % [title_id, title.seats, lowest, pay])
	return "\n".join(lines)


## `reward` is null for a rank or a title that pays nothing.
func _describe_pay(reward: FourXReward, interval_seconds: int) -> String:
	if not reward:
		return ""

	return ", pays %s every %d seconds" % [RewardBox.list(reward), interval_seconds]


## Empty when nothing is missing. `right` is what a player lacks who may not do it.
func _list(missing: Array[FourXMissing], right: String = "the lead") -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in missing:
		match entry.reason:
			"NOT_PERMITTED":
				parts.append(right)
			"RANK_TOO_LOW":
				parts.append("at least the rank %s" % entry.id)
			"RANK_FULL", "TITLE_FULL":
				parts.append("a free seat, %d of %d are taken" % [entry.needed, entry.available])
			"DESCRIPTION_TOO_LONG":
				parts.append("%d characters fewer" % (entry.needed - entry.available))
			_:
				parts.append(entry.reason)
	return "Missing: %s" % ", ".join(parts) if not parts.is_empty() else ""
