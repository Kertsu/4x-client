extends GutTest
## What is written down doesn't depend on which of two players a server answers first.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")
const ScriptedConnection := preload("../support/scripted_connection.gd")
const Transcript := preload("transcript.gd")

const FIRST_BASE := "11111111-1111-4111-8111-111111111111"
const SECOND_BASE := "22222222-2222-4222-8222-222222222222"

const EXPECTED: Array[String] = [
	"GET /bases/#1 -> 200",
	"player 2: GET /bases/#1 -> 404 NOT_FOUND, wait 0",
	"player 2: GET /bases/#2 -> 200",
]


func test_two_players_can_be_answered_in_any_order() -> void:
	assert_eq(_lines_when_answered([0, 1, 1]), EXPECTED)
	assert_eq(_lines_when_answered([1, 0, 1]), EXPECTED)
	assert_eq(_lines_when_answered([1, 1, 0]), EXPECTED)


## `order` has whose question is answered next.
func _lines_when_answered(order: Array[int]) -> Array[String]:
	var servers: Array[ScriptedConnection] = [ScriptedConnection.new(), ScriptedConnection.new()]
	var players: Array[Transcript] = [Transcript.new(servers[0]), Transcript.new(servers[1])]
	@warning_ignore("missing_await")
	_ask(players[0], [FIRST_BASE])
	@warning_ignore("missing_await")
	_ask(players[1], [FIRST_BASE, SECOND_BASE])

	for player: int in order:
		if player == 1 and servers[1].sent.size() == 1:
			servers[1].answer(404, {"error": "NOT_FOUND"})
		else:
			servers[player].answer(200, {})
	return Transcript.lines_of(players)


## Asks for one base after the other.
func _ask(player: Transcript, base_ids: Array[String]) -> void:
	for base_id: String in base_ids:
		await player.send(RequestScript.read("/bases/%s" % base_id))
