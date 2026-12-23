extends "order_row.gd"
## A building, and the order to upgrade it. One that a base can have several of has a row for each.

var _building_id: String
var _slot: int


func _init(client: FourXClient, building_id: String, slot: int) -> void:
	super(client, "Upgrade")
	_building_id = building_id
	_slot = slot


func redraw() -> void:
	_show_order(
		"%s, level %d" % [Wording.building(_building_id, _slot), _level()],
		_client.cost_of_upgrade(_building_id, _slot),
		_client.missing_for_upgrade(_building_id, _slot)
	)


func _give_order() -> FourXResult:
	return await _client.upgrade(_building_id, _slot)


func _level() -> int:
	return _client.level_of(_building_id, _slot)
