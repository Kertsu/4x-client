extends GutTest
## Two servers that answer the same have the same transcript, and any difference is found.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")
const ScriptedConnection := preload("../support/scripted_connection.gd")
const Transcript := preload("transcript.gd")

const FIRST_BASE := "11111111-1111-4111-8111-111111111111"
const SECOND_BASE := "22222222-2222-4222-8222-222222222222"

const EXPECTED: Array[String] = [
	"GET /bases/#1 -> 200 {}",
	"player 2: GET /bases/#1 -> 404 NOT_FOUND, wait 0",
	"player 2: GET /bases/#2 -> 200 {}",
]


func test_two_players_can_be_answered_in_any_order() -> void:
	assert_eq(_lines_when_answered([0, 1, 1]), EXPECTED)
	assert_eq(_lines_when_answered([1, 0, 1]), EXPECTED)
	assert_eq(_lines_when_answered([1, 1, 0]), EXPECTED)


## Nobody can forget to say what the client takes from an answer: then it has to be the same whole.
func test_writes_down_all_of_an_answer_that_it_does_not_know() -> void:
	var server := ScriptedConnection.new()
	var player := Transcript.new(server)
	@warning_ignore("missing_await")
	_ask(player, [FIRST_BASE, FIRST_BASE])
	server.answer(200, {"next": SECOND_BASE, "isNew": true})
	# A reward has resources, like a base.
	server.answer(200, {"resources": {"food": 10}})

	var lines := Transcript.lines_of([player])
	assert_eq(lines[0], 'GET /bases/#1 -> 200 {"isNew":true,"next":"#2"}')
	assert_eq(lines[1], 'GET /bases/#1 -> 200 {"resources":{"food":10.0}}')


func test_all_answers_belong_to_a_script() -> void:
	for file: String in DirAccess.get_files_at("res://tests/scenarios/answers"):
		var script := "res://tests/scenarios/test_%s.gd" % file.get_basename()
		assert_true(FileAccess.file_exists(script), "%s belongs to a script" % file)


func test_finds_the_first_difference() -> void:
	assert_eq(Transcript.find_difference(["a", "b"], ["a", "b"]), "")
	assert_string_starts_with(
		Transcript.find_difference(["a", "b", "c"], ["a", "x"]), "Answer 2 is"
	)
	assert_eq(Transcript.find_difference(["a"], ["a", "b"]), "1 answers, and the engine gave 2")
	assert_eq(Transcript.find_difference(["a", "b"], ["a"]), "2 answers, and the engine gave 1")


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
