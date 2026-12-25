extends VBoxContainer
## How many prizes wait, and a row for each.

signal told(text: String)

const PrizeRow := preload("prize_row.gd")
const Wording := preload("wording.gd")

var _client: FourXClient
var _title := Label.new()
var _rows: Dictionary[String, PrizeRow] = {}
## Whether the server decides about one. Until then, nobody knows how much room is left for another.
var _is_claiming := false


func _init(client: FourXClient) -> void:
	_client = client
	add_child(_title)


## Asks the client again and shows the answers. The first time it knows nothing yet.
func redraw() -> void:
	var prizes := _client.prizes
	if not prizes.is_known():
		_title.text = "Asking the server…"
		return

	_title.text = "Prizes waiting: %d" % prizes.waiting()
	var gone := _rows.duplicate()
	var place := 1
	for prize: FourXPrize in prizes.all():
		if prize.id not in _rows:
			_add_row(prize.id)
		_rows[prize.id].redraw(prize, prizes.time_to_claim(prize), _is_claiming)
		move_child(_rows[prize.id], place)
		place += 1
		gone.erase(prize.id)
	for id: String in gone:
		_rows[id].queue_free()
		_rows.erase(id)


func _add_row(prize_id: String) -> void:
	var row := PrizeRow.new()
	row.claim_pressed.connect(_claim.bind(prize_id))
	add_child(row)
	_rows[prize_id] = row


## The row is gone as soon as the prize is, so it can't wait for the result itself.
func _claim(prize_id: String) -> void:
	_is_claiming = true
	redraw()
	var claim := await _client.prizes.claim(prize_id)
	_is_claiming = false
	redraw()

	if claim.ok:
		told.emit("You got %s." % Wording.reward(claim.reward))
	else:
		told.emit("Claim a prize: %s" % claim.reason)
