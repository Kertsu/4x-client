extends VBoxContainer
## One player: what they show of themselves, everything they can change of it, their alliance, and
## who they see on the map.

const AllianceBox := preload("alliance_box.gd")
const HelpBox := preload("help_box.gd")

const NO_FRAME := "no frame"

var _client: FourXClient

var _shown := _new_label()
var _name := LineEdit.new()
var _rename := Button.new()
var _missing := _new_label()
var _motto := LineEdit.new()
## A button for each picture and each frame, by its id.
var _avatars: Dictionary[String, Button] = {}
var _frames: Dictionary[String, Button] = {}
## A button for each item, by its id.
var _items: Dictionary[String, Button] = {}
var _alliance: AllianceBox
var _help: HelpBox
var _others := _new_label()
var _news := _new_label()


func _init(client: FourXClient) -> void:
	_client = client
	client.profile.changed.connect(redraw)
	client.base_changed.connect(redraw)

	add_child(_shown)
	_name.placeholder_text = "Another name"
	_name.text_changed.connect(redraw.unbind(1))
	_rename.pressed.connect(_order.bind(_rename, _give_name))
	add_child(_line_of([_name, _rename]))
	add_child(_missing)

	for avatar_id: String in client.profile.avatar_ids():
		_avatars[avatar_id] = _new_button(client.profile.set_avatar.bind(avatar_id))
	add_child(_line_of(_avatars.values()))
	for frame_id: String in [""] + client.profile.frame_ids():
		_frames[frame_id] = _new_button(client.profile.set_frame.bind(frame_id))
	add_child(_line_of(_frames.values()))
	for item_id: String in client.item_ids():
		_items[item_id] = _new_button(client.use_item.bind(item_id))
	add_child(_line_of(_items.values()))

	_motto.placeholder_text = "A motto"
	var set_motto := Button.new()
	set_motto.text = "Set motto"
	set_motto.pressed.connect(_order.bind(set_motto, _give_motto))
	add_child(_line_of([_motto, set_motto]))
	_alliance = AllianceBox.new(client.alliance, _order)
	add_child(_alliance)
	_help = HelpBox.new(client, _order)
	add_child(_help)
	add_child(_others)
	add_child(_news)
	add_child(HSeparator.new())


## Asks the client again and shows the answers.
func redraw() -> void:
	var profile := _client.profile
	if not profile.is_known():
		_shown.text = "Reading the profile…" if _client.is_signed_in() else "Signing in…"
		return

	_shown.text = (
		"%s\n%s, %s\n%s"
		% [profile.name(), profile.avatar(), _name_of(profile.frame()), profile.motto()]
	)
	_rename.text = "Rename for %d gems" % profile.rename_cost().resources["gems"]
	_missing.text = _describe(profile.missing_for_rename(_name.text)) if _name.text else ""
	for avatar_id: String in _avatars:
		_avatars[avatar_id].text = _label(avatar_id, profile.is_avatar_unlocked(avatar_id))
	for frame_id: String in _frames:
		var is_unlocked := not frame_id or profile.is_frame_unlocked(frame_id)
		_frames[frame_id].text = _label(_name_of(frame_id), is_unlocked)
	for item_id: String in _items:
		_items[item_id].text = "Use %s (%d)" % [item_id, _client.items_of(item_id)]
		_items[item_id].tooltip_text = _describe(_client.missing_for_item(item_id))

	_alliance.redraw()
	_help.redraw()
	var everywhere := Rect2i(Vector2i.ZERO, _client.map.size())
	var names: PackedStringArray = []
	for base: FourXMapBase in _client.map.bases_in(everywhere):
		var tag := "[%s] " % base.alliance_tag if base.alliance_tag else ""
		var ally := " (ally)" if _client.alliance.is_ally(base.id) else ""
		names.append("%s%s, %s%s" % [tag, base.name, base.avatar, ally])
	names.sort()
	_others.text = "On the map: %s" % "; ".join(names)


## Null for a player in none.
func find_alliance() -> FourXAlliance:
	return _client.alliance.mine()


## Somebody tells the player the id of an alliance, as in a chat.
func take_alliance_id(alliance_id: String) -> void:
	_alliance.take_id(alliance_id)


func tell(text: String) -> void:
	_news.text = text


func _give_name() -> FourXResult:
	return await _client.profile.rename(_name.text)


func _give_motto() -> FourXResult:
	return await _client.profile.set_motto(_motto.text)


## The buttons also work while something is locked or missing, so you can see how the server refuses
## it.
func _order(button: Button, order: Callable) -> void:
	button.disabled = true
	var result: FourXResult = await order.call()
	# The button of a request goes with it.
	if is_instance_valid(button):
		button.disabled = false
	tell("Done" if result.ok else "Refused: %s" % result.reason)
	redraw()


func _describe(missing: Array[FourXMissing]) -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in missing:
		match entry.reason:
			"INVALID_NAME" when entry.needed < entry.available:
				parts.append("at least %d letters" % entry.available)
			"INVALID_NAME" when entry.needed > entry.available:
				parts.append("at most %d letters" % entry.available)
			"INVALID_NAME":
				parts.append("only letters, digits, spaces, _ and -")
			"RENAME_COOLDOWN":
				parts.append("%d seconds of patience" % entry.needed)
			"INSUFFICIENT_RESOURCES", "INSUFFICIENT_ITEMS":
				parts.append("%d more %s" % [entry.needed - entry.available, entry.id])
			"ALREADY_UNLOCKED":
				parts.append("nothing, you have it")
			_:
				parts.append(entry.reason)

	return "Nothing missing" if parts.is_empty() else "Missing: %s" % ", ".join(parts)


func _name_of(frame_id: String) -> String:
	return frame_id if frame_id else NO_FRAME


func _label(id: String, is_unlocked: bool) -> String:
	return id if is_unlocked else "%s (locked)" % id


func _new_button(order: Callable) -> Button:
	var button := Button.new()
	button.pressed.connect(_order.bind(button, order))
	return button


func _line_of(controls: Array) -> HFlowContainer:
	var container := HFlowContainer.new()
	for control: Control in controls:
		if control is LineEdit:
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		container.add_child(control)
	return container


func _new_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
