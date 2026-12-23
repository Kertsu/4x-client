extends VBoxContainer
## Every offer of the server's store.

signal told(text: String)

const OfferRow := preload("offer_row.gd")

var _client: FourXClient
var _title := Label.new()
var _rows: Dictionary[String, OfferRow] = {}


func _init(client: FourXClient) -> void:
	_client = client
	add_child(_title)


## Asks the client again and shows the answers. The first time it knows nothing yet.
func redraw() -> void:
	var offers := _client.store.offers()
	_title.visible = not _client.store.is_known()
	_title.text = "Asking the server…"
	for offer: FourXOffer in offers:
		if offer.id not in _rows:
			_add_row(offer.id)
		_rows[offer.id].offer = offer
		_rows[offer.id].redraw()


func _add_row(offer_id: String) -> void:
	var row := OfferRow.new(_client, "Buy")
	row.refused.connect(told.emit)
	add_child(row)
	_rows[offer_id] = row
