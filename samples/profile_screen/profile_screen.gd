extends Control
## Two players on one fake server, each with a profile to change and an alliance to found, join or
## lead. Try a name that the other one has.
##
## Like the other samples it uses only the add-on's public classes. The buttons at the top aren't
## part of a game. They put the fake server in the states a profile can be in.

const PlayerCard := preload("player_card.gd")

const PACK_FOLDER := "res://samples/profile_screen/pack"

const PLAYERS := 2

## Enough to see that something is under way.
const ANSWER_DELAY_SECONDS := 0.2
const SECONDS_BETWEEN_REDRAWS := 0.25
const SECONDS_TO_SKIP := 20

var _fake := FourXFakeServer.new(FourXPackFolder.new(PACK_FOLDER))
var _cards: Array[PlayerCard] = []

@onready var _no_connection: CheckBox = %NoConnection
@onready var _skip: Button = %Skip
@onready var _lose_answer: Button = %LoseAnswer
@onready var _share_ids: Button = %ShareIds
@onready var _add_request: Button = %AddRequest
@onready var _players: Container = %Players


func _ready() -> void:
	var redraw := Timer.new()
	redraw.wait_time = SECONDS_BETWEEN_REDRAWS
	redraw.autostart = true
	redraw.timeout.connect(_redraw)
	add_child(redraw)

	_no_connection.toggled.connect(func(is_on: bool) -> void: _fake.is_reachable = not is_on)
	_skip.pressed.connect(func() -> void: _fake.skip(SECONDS_TO_SKIP))
	_lose_answer.pressed.connect(func() -> void: _fake.lose_next_answer())
	_share_ids.pressed.connect(_tell_the_others_every_id)
	_add_request.pressed.connect(_let_somebody_ask_every_alliance)
	_fake.answer_delay_seconds = ANSWER_DELAY_SECONDS
	for index: int in PLAYERS:
		await _add_player()


func _add_player() -> void:
	var client := FourXClient.new(_fake, FourXPackFolder.new(PACK_FOLDER))
	add_child(client)
	var card := PlayerCard.new(client)
	_players.add_child(card)
	_cards.append(card)

	var result := await client.sign_in()
	if not result.ok:
		card.tell("Can't sign in: %s" % result.reason)
		return

	# These go to the player who signed in last.
	for item_id: String in client.item_ids():
		_fake.set_items(item_id, 1)


## The client can't list alliances yet. In a game, somebody who is in one shares its id, for example
## in a chat.
func _tell_the_others_every_id() -> void:
	for card: PlayerCard in _cards:
		var alliance := card.find_alliance()
		if alliance:
			for other: PlayerCard in _cards:
				if other != card:
					other.take_alliance_id(alliance.id)


func _let_somebody_ask_every_alliance() -> void:
	for card: PlayerCard in _cards:
		var alliance := card.find_alliance()
		if alliance:
			_fake.add_join_request(_fake.add_player(), alliance.id)


func _redraw() -> void:
	for card: PlayerCard in _cards:
		card.redraw()
