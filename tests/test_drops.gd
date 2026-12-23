extends "support/client_test.gd"
## Items that give something by chance: what a game hears of it, and when.

const PackInMemory := preload("support/pack_in_memory.gd")

var openings: Array[FourXOpening]


func before_each() -> void:
	super()
	openings = []
	for item_id: String in ["golden-egg", "red-ticket", "crown"]:
		server.set_items(item_id, 20)
	await client.sign_in()
	line.sent.clear()
	news.clear()


func pack_folder() -> String:
	return "res://tests/content_with_drops"


func test_says_what_was_in_it_when_the_base_has_it() -> void:
	_decide(["dust", "treasure", "dust"])
	var amounts: Array[int] = []
	client.base_changed.connect(func() -> void: amounts.append(client.amount_of("food")))
	var opening := await client.use_item("golden-egg", 3)

	assert_true(opening.ok)
	assert_eq(opening.entries, {"treasure": 1, "dust": 2})
	assert_eq(opening.reward.resources, {"gems": 7, "food": 600})
	assert_eq(opening.reward.items, {"crown": 1})
	assert_eq(client.items_of("golden-egg"), 17)
	assert_eq(client.items_of("crown"), 21)
	assert_eq(client.amount_of("gems"), 7)
	assert_eq(amounts, [700])
	assert_eq(news, ["changed"])
	assert_eq(line.reads(), 0)


## A game from before there were openings keeps every result as a `FourXResult`.
func test_every_other_item_has_an_empty_opening() -> void:
	var result: FourXResult = await client.use_item("crown", 2)
	assert_true(result.ok)
	result = FourXResult.success()

	var opening := await client.use_item("crown")
	assert_true(opening.ok)
	assert_eq([opening.entries, opening.debt_paid], [{}, {}])
	assert_eq([opening.reward.resources, opening.reward.items], [{}, {}])
	assert_eq(client.items_of("crown"), 17)


func test_a_refused_opening_is_empty() -> void:
	_decide(["treasure"])
	var opening := await client.use_item("golden-egg", 21)
	assert_eq(opening.reason, "INSUFFICIENT_ITEMS")
	assert_eq(opening.entries, {})
	assert_eq((await client.use_item("golden-egg", 10_001)).reason, "BAD_REQUEST")

	assert_eq((await client.use_item("golden-egg")).entries, {"treasure": 1}, "it still waits")


func test_a_lost_answer_gives_what_was_rolled_first() -> void:
	_decide(["treasure", "dust", "nothing", "eggs"])
	line.lost_answers = 1
	_open("golden-egg", 2)
	assert_eq(openings, [])
	clock.advance(1)

	assert_true(openings[0].ok)
	assert_eq(openings[0].entries, {"treasure": 1, "dust": 1})
	assert_eq(openings[0].reward.resources, {"gems": 7, "food": 300})
	assert_eq(line.sent_to("/use").size(), 2)
	assert_eq(client.items_of("golden-egg"), 18)
	assert_eq(client.amount_of("gems"), 7)

	_open("golden-egg", 2)
	assert_eq(openings[1].entries, {"eggs": 1, "nothing": 1})


func test_an_opening_without_an_answer_shows_up_in_the_base() -> void:
	_decide(["treasure"])
	line.lost_answers = 1
	_open("golden-egg", 1)
	line.is_cut = true
	clock.advance(31)
	assert_eq(openings[0].reason, FourXResult.NO_ANSWER)
	assert_eq(openings[0].entries, {})
	assert_eq(client.items_of("golden-egg"), 20)

	line.is_cut = false
	clock.advance(15)
	assert_eq(client.items_of("golden-egg"), 19)
	assert_eq(client.amount_of("gems"), 7)


func test_two_openings_at_once_have_their_own_results() -> void:
	_decide(["treasure", "dust"])
	_open("golden-egg", 1)
	_open("golden-egg", 1)

	assert_eq(openings[0].entries, {"treasure": 1})
	assert_eq(openings[1].entries, {"dust": 1})


func test_what_comes_out_can_be_opened_too() -> void:
	_decide(["eggs"])
	await client.use_item("golden-egg")
	assert_eq(client.items_of("silver-egg"), 2)
	assert_true(client.find_item("silver-egg").is_supported())
	assert_eq(reasons(client.missing_for_item("silver-egg", 2)), [])

	assert_eq((await client.use_item("silver-egg", 2)).entries, {"feather": 2})
	assert_eq(client.items_of("silver-egg"), 0)


## The tables stay on the server, and its pack can be newer than the one in the game: there the egg
## is a crate, and nobody has heard of the ticket.
func test_opens_what_the_game_has_no_table_for() -> void:
	var egg := {"id": "golden-egg", "effect": {"type": "resources", "amounts": {}}}
	var pebble := {"id": "pebble", "effect": {"type": "drop", "drop": "gravel"}}
	var kinds := {"resources": [], "buildings": [], "items": [egg, pebble]}
	server.set_items("pebble", 1)
	client.free()
	client = FourXClient.new(line, PackInMemory.new(kinds), sessions, clock)
	add_child_autofree(client)
	assert_true((await client.sign_in()).ok)

	_decide(["eggs"])
	server.decide_next_roll("red-ticket", "star")
	assert_eq((await client.use_item("golden-egg")).entries, {"eggs": 1})
	assert_eq((await client.use_item("red-ticket")).entries, {"star": 1})
	assert_eq((await client.use_item("pebble")).entries, {"stone": 1})


## The base is there, so the game can go on with it.
func test_an_opening_that_can_not_be_read_leaves_the_base_right() -> void:
	line.switch_to(Garbler.new(server))
	var opening := await client.use_item("golden-egg")

	assert_eq(opening.reason, FourXResult.ANSWER_UNREADABLE)
	assert_eq(opening.entries, {})
	assert_eq(client.items_of("golden-egg"), 19)


func test_needs_a_player() -> void:
	client.sign_out()
	var opening := await client.use_item("golden-egg")

	assert_eq(opening.reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(opening.entries, {})


## A server that says what was opened in words that this version doesn't know.
class Garbler:
	extends FourXConnection
	var _server: FourXConnection

	func _init(server: FourXConnection) -> void:
		_server = server

	func address() -> String:
		return _server.address()

	func send(request: Request) -> Answer:
		var answer := await _server.send(request)
		if answer.body.has("opened"):
			answer.body["opened"] = {"entries": "many"}
		return answer


func _decide(entry_ids: Array[String]) -> void:
	for entry_id: String in entry_ids:
		server.decide_next_roll("golden-egg", entry_id)


func _open(item_id: String, count: int) -> void:
	@warning_ignore("missing_await")
	_keep_opening(item_id, count)


func _keep_opening(item_id: String, count: int) -> void:
	openings.append(await client.use_item(item_id, count))
