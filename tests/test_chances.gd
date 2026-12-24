extends "support/client_test.gd"
## The chances of random rewards and their guarantees: what a game learns, when, and what that
## reads.

const PackInMemory := preload("support/pack_in_memory.gd")
const Request := preload("res://addons/4x_client/connection/request.gd")

const MINUTE := 60.0

var drops: FourXDrops
## How often the part said that something changed.
var changes: int
var openings: Array[FourXOpening]


func before_each() -> void:
	super()
	openings = []
	drops = client.drops
	changes = 0
	drops.changed.connect(func() -> void: changes += 1)
	for item_id: String in ["golden-egg", "red-ticket", "iron-key", "copper-key", "crown"]:
		server.set_items(item_id, 20)
	await client.sign_in()
	line.sent.clear()


func pack_folder() -> String:
	return "res://tests/content_with_drops"


func test_has_the_chances_a_moment_after_the_first_question() -> void:
	assert_false(drops.is_known("golden-egg"))
	assert_eq(drops.chances_of("golden-egg"), [])
	assert_eq(drops.refusal_of("golden-egg"), "", "it is only on its way")
	assert_eq([line.sent.size(), changes], [0, 0])
	clock.advance(0)

	assert_true(drops.is_known("golden-egg"))
	assert_eq(_percents("golden-egg"), [10.0, 20.0, 60.0, 10.0])
	assert_eq(drops.refusal_of("golden-egg"), "")
	assert_eq([line.sent.size(), changes], [1, 1])


func test_a_game_that_never_asks_causes_no_request() -> void:
	assert_true(drops.is_known(), "nothing is missing")
	await client.use_item("red-ticket", 5)
	clock.advance(10 * MINUTE)

	assert_eq(line.sent.filter(func(sent: Request) -> bool: return "drops" in sent.path), [])


## A shop draws a list of crates several times a second.
func test_asks_once_for_every_table_and_again_after_five_minutes() -> void:
	for look: int in 3:
		for item_id: String in [
			"golden-egg", "red-ticket", "blue-ticket", "iron-key", "silver-egg"
		]:
			drops.chances_of(item_id)
			drops.refusal_of(item_id)
			drops.guaranteed_in(item_id)
		clock.advance(0)
	assert_eq(
		_read_paths(), ["/drops/egg", "/drops/wheel", "/drops/chest", "/drops/nest", "the counts"]
	)

	clock.advance(5 * MINUTE - 0.1)
	_look_at("golden-egg")
	_look_at("silver-egg")
	assert_eq(line.sent.size(), 5)
	clock.advance(0.1)
	assert_eq(line.sent.size(), 5, "nobody asks")
	_look_at("golden-egg")
	_look_at("silver-egg")
	assert_eq(_read_paths().slice(5), ["/drops/egg", "/drops/nest"])


func test_reads_no_counts_for_a_table_without_a_guarantee() -> void:
	for item_id: String in ["golden-egg", "silver-egg", "black-key"]:
		_look_at(item_id)
		assert_eq(drops.guaranteed_in(item_id), 0)
		assert_true(drops.is_known(item_id))
		assert_true(drops.is_known())
		clock.advance(0)
	await client.use_item("golden-egg")

	assert_eq(line.sent_to("/bases/%s/drops" % _base_id()), [])


## A shop may not sell what it can't show the chances of, so it has to know why.
func test_tells_apart_why_there_are_no_chances() -> void:
	_look_at("silver-egg")
	assert_eq([drops.is_known("silver-egg"), drops.refusal_of("silver-egg")], [true, "ODDS_HIDDEN"])
	assert_eq([drops.is_known("crown"), drops.refusal_of("crown")], [true, ""])
	assert_eq([drops.is_known("nonsense"), drops.refusal_of("nonsense")], [true, ""])
	assert_eq([drops.is_known("golden-egg"), drops.refusal_of("golden-egg")], [false, ""])
	assert_eq(line.sent.size(), 1)

	client.free()
	var ghost := {"id": "ghost", "effect": {"type": "drop", "drop": "ghosts"}}
	var kinds := {"resources": [], "buildings": [], "items": [ghost]}
	client = FourXClient.new(line, PackInMemory.new(kinds), sessions, clock)
	add_child_autofree(client)
	await client.sign_in()
	drops = client.drops
	_look_at("ghost")
	assert_eq([drops.is_known("ghost"), drops.refusal_of("ghost")], [true, "UNKNOWN_DROP"])
	assert_eq(drops.chances_of("ghost"), [])


func test_says_after_half_a_minute_that_there_is_no_answer() -> void:
	line.is_cut = true
	_ask_for(29, "golden-egg")
	assert_eq([drops.is_known("golden-egg"), drops.refusal_of("golden-egg")], [false, ""])
	assert_eq(changes, 0)
	_ask_for(2, "golden-egg")
	assert_eq(drops.refusal_of("golden-egg"), FourXResult.NO_ANSWER)
	assert_false(drops.is_known("golden-egg"))
	_ask_for(100, "golden-egg")
	assert_eq(changes, 1, "it is told once")

	line.is_cut = false
	_ask_for(35, "golden-egg")
	assert_eq(_percents("golden-egg"), [10.0, 20.0, 60.0, 10.0])
	assert_eq(drops.refusal_of("golden-egg"), "")


func test_says_that_the_server_fails_and_goes_on_trying() -> void:
	line.failing_path = "/drops/egg"
	_ask_for(35, "golden-egg")
	assert_eq(drops.refusal_of("golden-egg"), "HTTP_500")
	_look_at("red-ticket")
	assert_eq(drops.guaranteed_in("red-ticket"), 4, "it holds up no other table")

	line.failing_path = ""
	_ask_for(70, "golden-egg")
	assert_eq(drops.refusal_of("golden-egg"), "")
	assert_eq(drops.chances_of("golden-egg").size(), 4)


func test_says_that_the_server_is_busy() -> void:
	server.is_busy = true
	_ask_for(35, "golden-egg")
	assert_eq(drops.refusal_of("golden-egg"), "SERVER_BUSY")

	server.is_busy = false
	_ask_for(5, "golden-egg")
	assert_eq(drops.refusal_of("golden-egg"), "")


## Such as from a newer engine. Then it is asked again, but less and less.
func test_says_that_the_answer_can_not_be_read() -> void:
	var garbler := Garbler.new(server, 200, '{"entries": "many"}')
	line.switch_to(garbler)
	_look_at("golden-egg")
	assert_push_error("4x-client can't read /drops/egg")
	assert_eq(drops.refusal_of("golden-egg"), FourXResult.ANSWER_UNREADABLE)
	assert_eq(drops.chances_of("golden-egg"), [])

	garbler.status = 403
	garbler.text = '{"error": "A_NEW_CODE"}'
	_ask_for(10, "golden-egg")
	assert_eq(drops.refusal_of("golden-egg"), "A_NEW_CODE")
	assert_lt(line.sent.size(), 8)

	line.switch_to(server)
	_ask_for(20, "golden-egg")
	assert_eq(drops.refusal_of("golden-egg"), "")


func test_keeps_what_it_knows_when_a_later_read_fails() -> void:
	_look_at("golden-egg")
	line.is_cut = true
	clock.advance(5 * MINUTE)
	_ask_for(40, "golden-egg")

	assert_eq(_percents("golden-egg"), [10.0, 20.0, 60.0, 10.0])
	assert_eq(drops.refusal_of("golden-egg"), "")
	assert_true(drops.is_known("golden-egg"))


## An update of the server's pack can take the chances away.
func test_shows_no_chances_any_more_once_the_server_hides_them() -> void:
	_look_at("golden-egg")
	server._drops._tables["egg"].shows_odds = false
	clock.advance(5 * MINUTE)
	_look_at("golden-egg")

	assert_eq(drops.chances_of("golden-egg"), [])
	assert_eq(drops.refusal_of("golden-egg"), "ODDS_HIDDEN")


func test_is_right_when_the_result_of_an_opening_comes() -> void:
	_look_at("red-ticket")
	assert_eq(drops.guaranteed_in("red-ticket"), 4)
	server.decide_next_roll("red-ticket", "blank")
	var told: Array[int] = [-1]
	drops.changed.connect(func() -> void: told[0] = drops.guaranteed_in("red-ticket"))
	line.sent.clear()
	line.seconds_back = 1
	_open("red-ticket")
	clock.advance(1)
	assert_eq(client.items_of("red-ticket"), 19)
	assert_eq(openings, [], "the counts are still on their way")
	clock.advance(1)

	assert_true(openings[0].ok)
	assert_eq(drops.guaranteed_in("red-ticket"), 3)
	assert_eq(told, [3])
	assert_eq(line.sent.size(), 2)


func test_another_item_brings_it_closer_when_they_share_a_count() -> void:
	_look_at("iron-key")
	server.decide_next_roll("copper-key", "rust")
	await client.use_item("copper-key")

	assert_eq(drops.guaranteed_in("iron-key"), 2)


func test_what_opens_nothing_reads_nothing() -> void:
	_look_at("red-ticket")
	line.sent.clear()
	await client.use_item("crown")
	drops.guaranteed_in("red-ticket")
	clock.advance(0)

	assert_eq(line.reads(), 0)


func test_two_openings_at_once_are_both_counted() -> void:
	_look_at("red-ticket")
	server.decide_next_roll("red-ticket", "blank")
	server.decide_next_roll("red-ticket", "blank")
	_open("red-ticket")
	_open("red-ticket")
	clock.advance(0)

	assert_eq(openings.size(), 2)
	assert_eq(drops.guaranteed_in("red-ticket"), 2)


func test_an_opening_without_an_answer_is_counted_once_there_is_a_connection() -> void:
	_look_at("red-ticket")
	server.decide_next_roll("red-ticket", "blank")
	line.lost_answers = 1
	_open("red-ticket")
	line.is_cut = true
	clock.advance(31)
	assert_eq(openings[0].reason, FourXResult.NO_ANSWER)
	assert_eq(drops.guaranteed_in("red-ticket"), 4)

	line.is_cut = false
	_ask_for(35, "red-ticket")
	assert_eq(drops.guaranteed_in("red-ticket"), 3)


## The items are open, so the player shouldn't wait for more than they must.
func test_the_result_comes_after_half_a_minute_without_the_counts() -> void:
	_look_at("red-ticket")
	server.decide_next_roll("red-ticket", "blank")
	line.silent_path = "/drops"
	_open("red-ticket")
	clock.advance(29)
	assert_eq(openings, [])
	clock.advance(2)
	assert_true(openings[0].ok)
	assert_eq(openings[0].entries, {"blank": 1})

	line.silent_path = ""
	clock.advance(MINUTE)
	assert_eq(drops.guaranteed_in("red-ticket"), 3)


func test_reads_again_after_a_sleep() -> void:
	_look_at("red-ticket")
	line.sent.clear()
	let_phone_sleep(20)
	clock.advance(5)
	_look_at("red-ticket")

	assert_eq(_read_paths().slice(-2), ["/drops/wheel", "the counts"])


## Sorting it, for example with the rarest first, is up to each screen.
func test_a_game_can_change_the_list_it_gets() -> void:
	_look_at("golden-egg")
	drops.chances_of("golden-egg").clear()

	assert_eq(drops.chances_of("golden-egg").size(), 4)


func test_knows_nothing_without_a_player() -> void:
	_look_at("red-ticket")
	client.sign_out()
	line.sent.clear()
	for item_id: String in ["red-ticket", "crown", ""]:
		assert_false(drops.is_known(item_id))
	assert_eq(drops.chances_of("red-ticket"), [])
	assert_eq(drops.refusal_of("red-ticket"), "")
	assert_eq(drops.guaranteed_in("red-ticket"), 0)
	clock.advance(MINUTE)
	assert_eq(line.sent, [])

	await client.sign_in()
	server.set_items("red-ticket", 1)
	assert_true((await client.use_item("red-ticket")).ok)
	assert_eq(line.sent_to("/drops"), [], "this player hasn't asked")
	_look_at("red-ticket")
	assert_between(drops.guaranteed_in("red-ticket"), 3, 4)


## The answer about the table comes first, and it says whether there is a count to ask for.
func test_nothing_is_known_as_a_whole_while_a_count_is_missing() -> void:
	drops.guaranteed_in("red-ticket")
	line.failing_path = "/bases/%s/drops" % _base_id()
	clock.advance(0)
	assert_false(drops.is_known())
	assert_false(drops.is_known("red-ticket"))
	assert_eq(drops.chances_of("red-ticket").size(), 4)
	assert_eq([drops.refusal_of("red-ticket"), drops.guaranteed_in("red-ticket")], ["", 0])

	line.failing_path = ""
	_ask_for(70, "red-ticket")
	assert_true(drops.is_known())
	assert_eq(drops.guaranteed_in("red-ticket"), 4)


## The player waits for the opening, and a list of crates on the same screen can wait.
func test_the_counts_go_before_the_tables_that_wait() -> void:
	_look_at("red-ticket")
	line.sent.clear()
	line.seconds_back = 1
	for item_id: String in ["golden-egg", "iron-key", "silver-egg", "pebble"]:
		drops.chances_of(item_id)
	clock.advance(0)
	_open("red-ticket")
	clock.advance(3)

	assert_eq(openings.size(), 1)
	assert_eq(_read_paths().slice(2, 3), ["the counts"])


func test_a_game_can_sign_out_when_it_hears_of_the_chances() -> void:
	drops.changed.connect(client.sign_out)
	drops.chances_of("golden-egg")
	clock.advance(0)

	assert_false(client.is_signed_in())
	assert_false(drops.is_known("golden-egg"))


func test_forgets_why_a_read_failed_when_the_player_leaves() -> void:
	line.is_cut = true
	_ask_for(31, "golden-egg")
	assert_eq(drops.refusal_of("golden-egg"), FourXResult.NO_ANSWER)
	line.is_cut = false
	client.sign_out()
	await client.sign_in()

	assert_eq(drops.refusal_of("golden-egg"), "")


func test_a_freed_client_leaves_nothing_behind() -> void:
	_look_at("red-ticket")
	var held: Array[WeakRef] = [weakref(drops), weakref(drops._guarantees)]
	held.append(weakref(drops._tables["wheel"]))
	held.append(weakref(drops._guarantees._kept))
	drops = null
	client.free()

	for each: WeakRef in held:
		assert_true(each.get_ref() == null)


## A server that says something else about every table.
class Garbler:
	extends FourXConnection
	var status: int
	var text: String
	var _server: FourXConnection

	func _init(server: FourXConnection, first_status: int, first_text: String) -> void:
		_server = server
		status = first_status
		text = first_text

	func address() -> String:
		return _server.address()

	func send(request: Request) -> Answer:
		if request.path.begins_with("/drops/"):
			return Answer.of(status, text)
		return await _server.send(request)


## Asks everything about an item, until there is nothing more to read.
func _look_at(item_id: String) -> void:
	# The first answer says whether there is a count to ask for.
	for read: int in 2:
		drops.guaranteed_in(item_id)
		clock.advance(0)


## Asks once a second, like a screen.
func _ask_for(seconds: int, item_id: String) -> void:
	for second: int in seconds:
		_look_at(item_id)
		clock.advance(1)


func _percents(item_id: String) -> Array:
	return drops.chances_of(item_id).map(func(chance: FourXChance) -> float: return chance.percent)


func _base_id() -> String:
	return sessions.find_session("line").base_id


func _read_paths() -> Array:
	return line.sent.map(
		func(sent: Request) -> String:
			return "the counts" if sent.path.begins_with("/bases/") else sent.path
	)


func _open(item_id: String) -> void:
	@warning_ignore("missing_await")
	_keep_opening(item_id)


func _keep_opening(item_id: String) -> void:
	openings.append(await client.use_item(item_id))
