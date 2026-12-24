extends VBoxContainer
## Building something, asking the alliance for help with it, and helping the others. The buttons are
## there for every upgrade, so you can see how the server refuses them.

const BUILDING_ID := "tower"

var _client: FourXClient

var _build := Button.new()
var _building := _new_label()
var _ask := Button.new()
var _requests := VBoxContainer.new()
## The row of every request that `_requests` shows, by its id.
var _rows: Dictionary[String, Row] = {}

## Gives an order for a button, as in `alliance_box.gd`.
var _order: Callable


## An upgrade that somebody wants help with.
class Row:
	extends VBoxContainer
	var label := Label.new()
	var button := Button.new()

	func _init() -> void:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.text = "Help"
		add_child(label)
		add_child(button)


func _init(client: FourXClient, order: Callable) -> void:
	_client = client
	_order = order

	_build.text = "Build a %s" % BUILDING_ID
	_build.pressed.connect(order.bind(_build, client.upgrade.bind(BUILDING_ID)))
	add_child(_build)
	add_child(_building)
	_ask.text = "Ask for help with it"
	_ask.pressed.connect(order.bind(_ask, _ask_for_help))
	add_child(_ask)
	add_child(_requests)


## Asks the client again and shows the answers.
func redraw() -> void:
	var builds := _client.builds()
	_building.visible = not builds.is_empty()
	_ask.visible = not builds.is_empty()
	if not builds.is_empty():
		var build := builds[0]
		_building.text = (
			"Your %s %d is done in %d seconds"
			% [build.building_id, build.level, ceili(_client.time_left(build))]
		)
		_ask.tooltip_text = _list(_client.alliance.missing_for_build_help(build))
	_redraw_requests()


func _redraw_requests() -> void:
	var alliance := _client.alliance
	var requests := alliance.build_help()
	var ids := requests.map(func(request: FourXHelpRequest) -> String: return request.id)
	for id: String in _rows.keys():
		if id not in ids:
			_rows[id].queue_free()
			_rows.erase(id)
	for request: FourXHelpRequest in requests:
		if request.id not in _rows:
			var row := Row.new()
			row.button.pressed.connect(_order.bind(row.button, alliance.help.bind(request)))
			_requests.add_child(row)
			_rows[request.id] = row
		_rows[request.id].label.text = _describe(request)
		_rows[request.id].button.tooltip_text = _list(alliance.missing_for_helping(request))


## The first one is the only one here, because the base builds one thing at a time.
func _ask_for_help() -> FourXResult:
	return await _client.alliance.ask_for_help(_client.builds()[0])


func _describe(request: FourXHelpRequest) -> String:
	var alliance := _client.alliance
	return (
		"%s: %s %d, %d seconds, %d of %d helped"
		% [
			"You" if request.is_own else request.name,
			request.building_id,
			request.level,
			ceili(alliance.time_to_help(request)),
			request.help_count,
			alliance.most_helps()
		]
	)


## Empty when nothing is missing.
func _list(missing: Array[FourXMissing]) -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in missing:
		match entry.reason:
			"NOT_IN_ALLIANCE":
				parts.append("an alliance")
			"BUILD_HELP_SELF":
				parts.append("somebody else")
			"BUILD_HELP_ALREADY_GIVEN":
				parts.append("another member, you have helped")
			"BUILD_HELP_ALREADY_REQUESTED":
				parts.append("nothing, you have asked")
			"BUILD_HELP_LIMIT_REACHED":
				parts.append("room, %d have helped" % entry.needed)
			_:
				parts.append(entry.reason)
	return "Missing: %s" % ", ".join(parts) if not parts.is_empty() else ""


func _new_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
