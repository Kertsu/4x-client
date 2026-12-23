extends VBoxContainer
## How many rewards of events wait, and a button for each.

signal told(text: String)

const Wording := preload("wording.gd")

var _client: FourXClient
var _title := Label.new()
## By the event and the tier.
var _buttons: Dictionary[String, Button] = {}


func _init(client: FourXClient) -> void:
	_client = client
	add_child(_title)


## Asks the client again and shows the answers. The first time it knows nothing yet.
func redraw() -> void:
	var events := _client.events
	_title.text = "Rewards waiting: %d" % events.waiting()
	for button: Button in _buttons.values():
		button.hide()

	for event: FourXEvent in events.all():
		for tier: FourXEventTier in event.tiers:
			if tier.is_waiting:
				var button := _button_for(event, tier)
				button.text = Wording.event_claim(event, tier, events.time_to_claim(event))
				button.show()


func _button_for(event: FourXEvent, tier: FourXEventTier) -> Button:
	var key := "%s %d" % [event.id, tier.index]
	if key not in _buttons:
		var button := Button.new()
		button.pressed.connect(_claim.bind(button, event, tier.index))
		add_child(button)
		_buttons[key] = button
	return _buttons[key]


## When it is refused, the next answer of the server shows why: the button stays, or it is gone.
func _claim(button: Button, event: FourXEvent, tier: int) -> void:
	button.disabled = true
	var claim := await _client.events.claim(event.id, tier)
	button.disabled = false

	if claim.ok:
		told.emit("You got %s." % Wording.reward(claim.reward))
	else:
		told.emit("Claim a reward of %s: %s" % [event.template_id, claim.reason])
