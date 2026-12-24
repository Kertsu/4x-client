extends VBoxContainer
## What happened to the base, how much of it is new, and buttons to mark it as read.

signal told(text: String)

const ReportRow := preload("report_row.gd")

var _client: FourXClient
var _title := Label.new()
var _button := Button.new()
var _rows: Dictionary[String, ReportRow] = {}


func _init(client: FourXClient) -> void:
	_client = client

	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.text = "Mark all as read"
	_button.pressed.connect(_on_pressed)

	var controls := HBoxContainer.new()
	controls.add_child(_title)
	controls.add_child(_button)
	add_child(controls)


## Asks the client again and shows the answers. The first time it knows nothing yet.
func redraw() -> void:
	var reports := _client.reports
	_button.visible = reports.unread_count() > 0
	if not reports.is_known():
		_title.text = "Asking the server…"
		return

	_title.text = "New: %d" % reports.unread_count()
	var gone := _rows.duplicate()
	var place := 1
	for report: FourXReport in reports.all():
		if report.id not in _rows:
			_add_row(report.id)
		_rows[report.id].redraw(report)
		move_child(_rows[report.id], place)
		place += 1
		gone.erase(report.id)
	for id: String in gone:
		_rows[id].queue_free()
		_rows.erase(id)


func _add_row(report_id: String) -> void:
	var row := ReportRow.new(_client, report_id)
	row.told.connect(told.emit)
	add_child(row)
	_rows[report_id] = row


func _on_pressed() -> void:
	var result := await _client.reports.mark_all_read()
	if not result.ok:
		told.emit("Mark all as read: %s" % result.reason)
