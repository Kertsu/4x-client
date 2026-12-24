extends VBoxContainer
## Every quest of the server, and how many rewards wait.

signal told(text: String)

const QuestRow := preload("quest_row.gd")

var _client: FourXClient
var _title := Label.new()
var _rows: Dictionary[String, QuestRow] = {}


func _init(client: FourXClient) -> void:
	_client = client
	add_child(_title)


## Asks the client again and shows the answers. The first time it knows nothing yet.
func redraw() -> void:
	var quests := _client.quests
	if not quests.is_known():
		_title.text = "Asking the server…"
		return

	_title.text = "Rewards waiting: %d" % quests.waiting()
	var gone := _rows.duplicate()
	var place := 1
	for quest: FourXQuest in quests.all():
		if quest.id not in _rows:
			_add_row(quest)
		_rows[quest.id].redraw(quest)
		move_child(_rows[quest.id], place)
		place += 1
		gone.erase(quest.id)
	for id: String in gone:
		_rows[id].queue_free()
		_rows.erase(id)


func _add_row(quest: FourXQuest) -> void:
	var row := QuestRow.new(_client, quest)
	row.told.connect(told.emit)
	add_child(row)
	_rows[quest.id] = row
