extends VBoxContainer
## The player's VIP level, and a bar for the way to the next one.

const Wording := preload("wording.gd")

var _client: FourXClient
var _title := Label.new()
var _bar := ProgressBar.new()


func _init(client: FourXClient) -> void:
	_client = client

	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 8
	add_child(_title)
	add_child(_bar)


## Asks the client again and shows the answers.
func redraw() -> void:
	_title.text = Wording.vip_level(_client.vip)

	var level := _client.vip.level()
	var is_last := level == _client.vip.last_level()
	_bar.min_value = 0 if is_last else _client.vip.points_for(level)
	_bar.max_value = 1 if is_last else _client.vip.points_for(level + 1)
	_bar.value = _client.vip.points()
