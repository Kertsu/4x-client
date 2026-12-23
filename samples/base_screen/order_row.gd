@abstract
extends VBoxContainer
## Something the player can order: what there is, what the order costs and what is missing for it.

signal refused(text: String)

const Wording := preload("wording.gd")

var _client: FourXClient
var _title := Label.new()
var _cost := Label.new()
## What the order would bring.
var _gain := Label.new()
var _missing := Label.new()
var _button := Button.new()
var _controls := HBoxContainer.new()


func _init(client: FourXClient, order_name: String) -> void:
	_client = client

	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gain.hide()
	_missing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button.text = order_name
	_button.pressed.connect(_on_pressed)

	_controls.add_child(_title)
	_controls.add_child(_button)
	for part: Control in [_controls, _cost, _gain, _missing, HSeparator.new()]:
		add_child(part)


## Asks the client again and shows the answers.
@abstract func redraw() -> void

## Gives the order this row is for.
@abstract func _give_order() -> FourXResult


## The button also works while something is missing, so you can see how the server refuses it.
func _show_order(title: String, cost: FourXCost, missing: Array[FourXMissing]) -> void:
	_title.text = title
	_cost.text = Wording.cost(cost)
	_cost.visible = cost.seconds > 0 or not (cost.resources.is_empty() and cost.items.is_empty())
	_missing.text = Wording.missing(missing)


## Nothing is shown for an empty text.
func _show_gain(text: String) -> void:
	_gain.text = text
	_gain.visible = text != ""


func _on_pressed() -> void:
	_button.disabled = true
	var result := await _give_order()
	_button.disabled = false

	if not result.ok:
		refused.emit("%s %s: %s" % [_button.text, _title.text, result.reason])
