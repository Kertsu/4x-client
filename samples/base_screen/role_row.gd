extends "order_row.gd"
## A role, what it gives, and the order to choose it. A game would ask the player to confirm that,
## because it is for good.

const BonusWording := preload("bonus_wording.gd")

var _role: FourXRole


func _init(client: FourXClient, role_id: String) -> void:
	super(client, "Choose")
	_role = client.find_role(role_id)


func redraw() -> void:
	_show_order(
		_role.id + (", yours" if _client.role() == _role.id else ""),
		FourXCost.new({}, {}, 0),
		_client.missing_for_role(_role.id)
	)
	_show_gain("Gives %s" % BonusWording.given(_role))


func _give_order() -> FourXResult:
	return await _client.choose_role(_role.id)
