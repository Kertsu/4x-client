extends HBoxContainer
## A march that is out, and the order to call it back.

signal refused(text: String)

var _client: FourXClient
var _march: FourXMarch
var _text := Label.new()
var _recall := Button.new()


func _init(client: FourXClient) -> void:
	_client = client
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recall.text = "Call back"
	_recall.pressed.connect(_on_pressed)
	add_child(_text)
	add_child(_recall)


func redraw(march: FourXMarch) -> void:
	_march = march
	var is_out := march.phase == FourXMarch.OUTBOUND
	var way := "there" if is_out else "back"
	var seconds := ceili(_client.marches.time_left(march))
	_text.text = "%s to %s: %s in %d s" % [march.army, march.spawn_id, way, seconds]
	_recall.visible = is_out


func _on_pressed() -> void:
	var result := await _client.marches.recall(_march)
	if not result.ok:
		refused.emit("Can't call it back: %s" % result.reason)
