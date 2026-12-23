extends VBoxContainer
## A formation: who is in it, whether it guards the base, and the buttons to save the army that is
## chosen and to send it.

signal save_pressed
signal send_pressed
signal guard_toggled(is_on: bool)

var _client: FourXClient
var _slot: int
var _text := Label.new()
var _guard := CheckBox.new()
var _save := Button.new()
var _send := Button.new()


func _init(client: FourXClient, slot: int) -> void:
	_client = client
	_slot = slot
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guard.text = "Guards the base"
	_guard.toggled.connect(guard_toggled.emit)
	_save.text = "Save guards"
	_save.pressed.connect(save_pressed.emit)
	_send.text = "Send formation"
	_send.pressed.connect(send_pressed.emit)
	_guard.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var buttons := HBoxContainer.new()
	for button: Button in [_guard, _save, _send]:
		buttons.add_child(button)
	add_child(_text)
	add_child(buttons)


## `spawn_id` is the hostile army to send it to, or empty.
func redraw(spawn_id: String) -> void:
	var army := _client.formations.find(_slot)
	var at_home := _client.formations.units_at_home_for(_slot)
	var line_up := "%s, at home %s" % [army, at_home] if army else "nothing saved"
	_text.text = "Formation %d: %s" % [_slot + 1, line_up]
	_guard.set_pressed_no_signal(_client.formations.is_defending(_slot))
	_send.disabled = army.is_empty() or spawn_id.is_empty()
