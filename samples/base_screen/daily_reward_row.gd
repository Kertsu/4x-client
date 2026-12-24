extends VBoxContainer
## The reward for coming back every day: whether one waits, the days in a row, and a button.

signal told(text: String)

const Wording := preload("wording.gd")

var _client: FourXClient
var _title := Label.new()
var _next := Label.new()
var _button := Button.new()


func _init(client: FourXClient) -> void:
	_client = client

	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.text = "Claim"
	_button.pressed.connect(_on_pressed)

	var controls := HBoxContainer.new()
	controls.add_child(_title)
	controls.add_child(_button)
	add_child(controls)
	add_child(_next)


## Asks the client again and shows the answers. The first time it knows nothing yet.
func redraw() -> void:
	var daily_reward := _client.daily_reward
	if not daily_reward.is_known():
		_title.text = "Asking the server…"
		return

	var is_waiting := daily_reward.is_waiting()
	var reward := Wording.daily_reward(daily_reward)
	_title.text = "Days in a row: %d" % daily_reward.streak()
	_next.text = ("Waiting: %s" if is_waiting else "Next: %s") % reward


## The button also works when nothing is waiting, so you can see how the server refuses it.
func _on_pressed() -> void:
	_button.disabled = true
	var claim := await _client.daily_reward.claim()
	_button.disabled = false

	if claim.ok:
		told.emit("You got %s." % Wording.reward(claim.reward, claim.vip_points))
	else:
		told.emit("Claim the daily reward: %s" % claim.reason)
