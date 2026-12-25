extends HBoxContainer
## One prize: what for, what is in it, what of that would be lost now, and a button to claim it.

signal claim_pressed

const Wording := preload("wording.gd")

var _text := Label.new()
var _button := Button.new()


func _init() -> void:
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button.text = "Claim"
	_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_button.pressed.connect(claim_pressed.emit)
	add_child(_text)
	add_child(_button)


## `is_claiming` is true until the server has decided about this prize or another one.
func redraw(prize: FourXPrize, time_left: float, is_claiming: bool) -> void:
	_text.text = Wording.prize(prize, time_left)
	_button.disabled = is_claiming
