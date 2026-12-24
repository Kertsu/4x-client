extends HBoxContainer
## One report of the inbox, and a button to mark it as read while it is new.

signal told(text: String)

const Wording := preload("wording.gd")

var _client: FourXClient
var _report_id: String
var _text := Label.new()
var _button := Button.new()


func _init(client: FourXClient, report_id: String) -> void:
	_client = client
	_report_id = report_id

	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button.text = "Mark as read"
	_button.pressed.connect(_on_pressed)
	add_child(_text)
	add_child(_button)


func redraw(report: FourXReport) -> void:
	_text.text = Wording.report(report)
	_button.visible = not report.is_read


## The button is gone at once, because the client doesn't wait for the server to show it.
func _on_pressed() -> void:
	var result := await _client.reports.mark_read(_report_id)
	if not result.ok:
		told.emit("Mark as read: %s" % result.reason)
