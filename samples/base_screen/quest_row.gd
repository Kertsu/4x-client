extends VBoxContainer
## A quest with its steps, and a button for each reward that can be claimed.

signal told(text: String)

const Wording := preload("wording.gd")

var _client: FourXClient
var _title := Label.new()
var _steps: Array[Label] = []
var _buttons: Array[Button] = []


func _init(client: FourXClient, quest: FourXQuest) -> void:
	_client = client
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_title)
	for step: FourXQuestStep in quest.steps:
		_add_step(quest.id, step.index)
	add_child(HSeparator.new())


func redraw(quest: FourXQuest) -> void:
	_title.text = Wording.quest(quest, _client.quests.time_left(quest))
	for index: int in mini(quest.steps.size(), _steps.size()):
		_steps[index].text = Wording.quest_step(quest.steps[index])
		_buttons[index].visible = quest.steps[index].is_waiting


func _add_step(quest_id: String, step: int) -> void:
	var text := Label.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var button := Button.new()
	button.text = "Claim"
	button.pressed.connect(_claim.bind(quest_id, step))
	_steps.append(text)
	_buttons.append(button)

	var controls := HBoxContainer.new()
	controls.add_child(text)
	controls.add_child(button)
	add_child(controls)


func _claim(quest_id: String, step: int) -> void:
	_buttons[step].disabled = true
	var claim := await _client.quests.claim(quest_id, step)
	_buttons[step].disabled = false

	if claim.ok:
		told.emit("You got %s." % Wording.reward(claim.reward))
	else:
		told.emit("Claim a reward of %s: %s" % [quest_id, claim.reason])
