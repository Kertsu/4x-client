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
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_recall.text = "Call back"
	_recall.pressed.connect(_on_pressed)
	add_child(_text)
	add_child(_recall)


func redraw(march: FourXMarch) -> void:
	_march = march
	var target := march.node_id if march.node_id else march.spawn_id
	var seconds := ceili(_client.marches.time_left(march))
	_text.text = "%s to %s: %s" % [march.army, target, _describe(march) % seconds]
	_recall.visible = march.phase in [FourXMarch.OUTBOUND, FourXMarch.GATHERING]


## With a place for the seconds that are left.
func _describe(march: FourXMarch) -> String:
	var haul := "%d %s" % [_client.marches.gathered_by(march), march.resource_id]
	match march.phase:
		FourXMarch.OUTBOUND:
			return "there in %d s"
		FourXMarch.GATHERING:
			return "gathering, has %s, leaves in %%d s" % haul
	if march.losses == march.army:
		return "nobody is left, over in %d s"
	return "back in %%d s with %s" % haul if march.node_id else "back in %d s"


func _on_pressed() -> void:
	var result := await _client.marches.recall(_march)
	if not result.ok:
		refused.emit("Can't call it back: %s" % result.reason)
