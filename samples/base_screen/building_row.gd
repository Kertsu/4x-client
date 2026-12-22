extends "order_row.gd"
## A building, and the order to upgrade it.

var _building_id: String


func _init(client: FourXClient, building_id: String) -> void:
	super(client, "Upgrade")
	_building_id = building_id


func redraw() -> void:
	_show_order(
		"%s, level %d" % [_building_id, _client.level_of(_building_id)],
		_client.cost_of_upgrade(_building_id),
		_client.missing_for_upgrade(_building_id)
	)


func _give_order() -> FourXResult:
	return await _client.upgrade(_building_id)
