extends VBoxContainer
## The player's VIP level, a bar for the way to the next one, what that one changes, and what the
## level gives every day.

signal told(text: String)

const BonusWording := preload("bonus_wording.gd")
const Wording := preload("wording.gd")

var _client: FourXClient
var _title := Label.new()
var _bar := ProgressBar.new()
var _next := Label.new()
var _reward := Label.new()
var _button := Button.new()


func _init(client: FourXClient) -> void:
	_client = client

	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 8
	_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reward.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button.text = "Claim for VIP"
	_button.pressed.connect(_on_pressed)

	var controls := HBoxContainer.new()
	controls.add_child(_reward)
	controls.add_child(_button)
	add_child(_title)
	add_child(_bar)
	add_child(_next)
	add_child(controls)


## Asks the client again and shows the answers.
func redraw() -> void:
	_title.text = Wording.vip_level(_client.vip)
	_reward.text = Wording.vip_reward(_client.vip)

	var level := _client.vip.level()
	var is_last := level == _client.vip.last_level()
	_bar.min_value = 0 if is_last else _client.vip.points_for(level)
	_bar.max_value = 1 if is_last else _client.vip.points_for(level + 1)
	_bar.value = _client.vip.points()

	_next.text = BonusWording.next_level(
		_client.vip.what_level_gives(level), _client.vip.what_level_gives(level + 1)
	)
	_next.visible = _client.vip.is_known() and _next.text != ""


## The button also works when nothing is waiting, so you can see how the server refuses it. The
## inbox says what came in.
func _on_pressed() -> void:
	_button.disabled = true
	var result := await _client.vip.claim()
	_button.disabled = false

	if result.ok:
		told.emit("You claimed the reward of your VIP level.")
	else:
		told.emit("Claim the VIP reward: %s" % result.reason)
