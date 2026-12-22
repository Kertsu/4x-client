extends "order_row.gd"
## A research, and the order to start its next level.

var _research_id: String


func _init(client: FourXClient, research_id: String) -> void:
	super(client, "Research")
	_research_id = research_id


func redraw() -> void:
	_show_order(
		"%s, level %d" % [_research_id, _client.research_level_of(_research_id)],
		_client.cost_of_research(_research_id),
		_client.missing_for_research(_research_id)
	)


func _give_order() -> FourXResult:
	return await _client.research(_research_id)
