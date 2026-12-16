extends "order_row.gd"
## A unit, and the order to train some.

const MOST_PER_ORDER := 10_000

var _unit_id: String
var _count := SpinBox.new()


func _init(client: FourXClient, unit_id: String) -> void:
	super(client, "Train")
	_unit_id = unit_id

	_count.min_value = 1
	_count.max_value = MOST_PER_ORDER
	_count.value_changed.connect(redraw.unbind(1))
	_controls.add_child(_count)
	_controls.move_child(_count, _button.get_index())


func redraw() -> void:
	_show_order(
		"%s, %d at home" % [_unit_id, _client.units_of(_unit_id)],
		_client.cost_of_training(_unit_id, _wanted()),
		_client.missing_for_training(_unit_id, _wanted())
	)


func _give_order() -> FourXResult:
	return await _client.train(_unit_id, _wanted())


func _wanted() -> int:
	return int(_count.value)
