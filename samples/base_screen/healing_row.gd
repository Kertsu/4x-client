extends "order_row.gd"
## The wounded of one unit, and the order to heal some. It only shows while there are any.

const MOST_PER_ORDER := 10_000

var _unit_id: String
var _count := SpinBox.new()


func _init(client: FourXClient, unit_id: String) -> void:
	super(client, "Heal")
	_unit_id = unit_id

	_count.min_value = 1
	_count.max_value = MOST_PER_ORDER
	_count.value_changed.connect(redraw.unbind(1))
	_controls.add_child(_count)
	_controls.move_child(_count, _button.get_index())


func redraw() -> void:
	var wounded := _client.wounded_of(_unit_id)
	visible = wounded > 0
	_show_order(
		"%s, %d wounded" % [_unit_id, wounded],
		_client.cost_of_healing(_unit_id, _wanted()),
		_client.missing_for_healing(_unit_id, _wanted())
	)


func _give_order() -> FourXResult:
	return await _client.heal(_unit_id, _wanted())


func _wanted() -> int:
	return int(_count.value)
