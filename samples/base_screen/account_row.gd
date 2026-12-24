extends VBoxContainer
## The player's account: its id for the support, and a way to delete it and to take that back. The
## stores want this inside the game.

signal told(text: String)
## The account will be deleted, and the player is signed out.
signal deleted

const Wording := preload("wording.gd")

var _client: FourXClient
var _title := Label.new()
var _button := Button.new()
## Whether the next press deletes the account.
var _is_asking := false


func _init(client: FourXClient) -> void:
	_client = client

	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button.pressed.connect(_on_pressed)
	add_child(_title)
	add_child(_button)


## Asks the client again and shows the answers. The first time it knows nothing yet.
func redraw() -> void:
	_title.text = Wording.account(_client.account)
	if _client.is_update_required():
		_title.text = ""
	_button.visible = _client.account.is_known()
	if _client.is_update_required():
		# It hears nothing about the account any more. It can delete it, and not take that back.
		_button.visible = not _client.account.is_to_be_deleted()
	if _client.account.is_to_be_deleted():
		_button.text = "Keep the account"
	else:
		_button.text = "Yes, delete everything" if _is_asking else "Delete the account"


## Deleting takes two presses.
func _on_pressed() -> void:
	if _client.account.is_to_be_deleted():
		await _keep()
	elif _is_asking:
		await _delete()
	else:
		_is_asking = true
		told.emit("This deletes your base and all you have. You can take it back for some days.")
		redraw()


func _delete() -> void:
	_button.disabled = true
	var result := await _client.account.delete()
	_button.disabled = false
	_is_asking = false

	if result.ok:
		deleted.emit()
	else:
		told.emit("Delete the account: %s" % result.reason)


func _keep() -> void:
	_button.disabled = true
	var result := await _client.account.keep()
	_button.disabled = false

	told.emit("You keep your account." if result.ok else "Keep the account: %s" % result.reason)
