extends "order_row.gd"
## An offer of the store, and the order to buy one.

## The button stays off this long after a purchase, so that a double tap doesn't buy two.
const SECONDS_AFTER_PURCHASE := 0.5

## As the client last described it.
var offer: FourXOffer


func redraw() -> void:
	_show_order(
		Wording.offer_title(_client, offer), offer.cost, _client.store.missing_for(offer.id)
	)
	_cost.text = "%s. %s" % [Wording.cost(offer.cost), Wording.offer_reward(_client, offer)]


func _give_order() -> FourXResult:
	var result := await _client.store.buy(offer.id)
	await get_tree().create_timer(SECONDS_AFTER_PURCHASE).timeout
	return result
