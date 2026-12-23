extends "order_row.gd"
## A research, and the order to start its next level.

const BonusWording := preload("bonus_wording.gd")

var _research_id: String


func _init(client: FourXClient, research_id: String) -> void:
	super(client, "Research")
	_research_id = research_id


func redraw() -> void:
	var level := _client.research_level_of(_research_id)
	_show_order(
		"%s, level %d" % [_research_id, level],
		_client.cost_of_research(_research_id),
		_client.missing_for_research(_research_id)
	)
	_show_gain(
		BonusWording.next_level(
			_client.what_research_gives(_research_id, level),
			_client.what_research_gives(_research_id, level + 1)
		)
	)


func _give_order() -> FourXResult:
	return await _client.research(_research_id)
