extends VBoxContainer
## Who has the most points in an event: the one that begins first, or the last one that was shown
## when there is none any more.

signal told(text: String)

const Wording := preload("wording.gd")

## The one that is shown, or null.
var event: FourXEvent

var _client: FourXClient
var _title := Label.new()
var _places := Label.new()
var _more := Button.new()


func _init(client: FourXClient) -> void:
	_client = client
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_title)
	_places.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_places)
	_more.text = "Show more places"
	_more.pressed.connect(_show_more)
	add_child(_more)


## Asks the client again and shows the answers. The first time it knows nothing yet.
func redraw() -> void:
	var events := _client.events.all()
	if not events.is_empty():
		event = events[0]
	visible = event != null
	if not visible:
		return

	_title.text = Wording.ranking_title(_client, event)
	_places.text = Wording.ranking(_client, event)
	_more.visible = _client.events.has_more_places(event)


## When it is refused, the button is still there to try again.
func _show_more() -> void:
	_more.disabled = true
	var result := await _client.events.more_places(event)
	_more.disabled = false

	if not result.ok:
		told.emit("Show more places: %s" % result.reason)
