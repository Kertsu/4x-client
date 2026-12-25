extends GutTest
## The chats of the fake server, by what it answers.

const ChangedPack := preload("../support/changed_pack.gd")
const HandClock := preload("../support/hand_clock.gd")

const FOLDER := "res://tests/content"

var clock: HandClock
var server: FourXFakeServer
var client: FourXClient
var ada: String


func before_each() -> void:
	clock = HandClock.new()
	server = FourXFakeServer.new(FourXPackFolder.new(FOLDER), clock)
	client = FourXClient.new(server, FourXPackFolder.new(FOLDER), null, clock)
	add_child_autofree(client)
	await client.sign_in()
	ada = server.add_player("Ada")


func test_gives_pages_like_the_engine() -> void:
	for number: int in 70:
		server.add_chat_message(ada, FourXChat.WORLD, str(number + 1))
	# What was asked for: the first and the last one, `next` and `lastSeq`.
	var cases: Dictionary[String, Array] = {
		"": [21, 70, 70, 70],
		"?after=0": [11, 60, 60, 70],
		"?after=30": [31, 70, 70, 70],
		"?after=69": [70, 70, 70, 70],
		"?after=70": [0, 0, 70, 70],
		"?after=99": [0, 0, 70, 70],
	}
	for query: String in cases:
		var body := _read("world/messages" + query).body
		var seqs := _seqs("world/messages" + query)
		var ends := [0, 0] if seqs.is_empty() else [seqs[0], seqs[-1]]
		var next: int = body.next
		var last: int = body.lastSeq
		assert_eq(ends + [next, last], cases[query], query)


func test_refuses_what_the_engine_does_not_take() -> void:
	for path: String in [
		"world/messages?after=-1",
		"world/messages?after=x",
		"world/messages?after=",
		"world/messages?after=9007199254740992",
		"guild/messages",
	]:
		var answer := _read(path)
		assert_eq([answer.status, answer.code()], [400, "BAD_REQUEST"], path)
	assert_eq(_read("alliance/messages").code(), "NOT_IN_ALLIANCE")


func test_a_message_from_outside_goes_by_the_rules_of_the_text() -> void:
	for text: String in ["", "a".repeat(41)]:
		server.add_chat_message(ada, FourXChat.WORLD, text)
		assert_push_error("refuses the message")
	server.add_chat_message(ada, FourXChat.ALLIANCE, "One")
	assert_push_error("NOT_IN_ALLIANCE")
	server.add_chat_message(ada, "direct", "One")
	assert_push_error("NOT_ENABLED")
	server.add_chat_message("nobody", FourXChat.WORLD, "One")
	assert_push_error("NOT_FOUND")
	assert_eq(_seqs("world/messages"), [])


## The time counts for them, too, when it is the player's own base.
func test_a_message_from_outside_starts_the_wait() -> void:
	server.add_chat_message(client.account._keeper.find_base().id, FourXChat.WORLD, "One")
	assert_eq((await client.chat.post(FourXChat.WORLD, "Two")).reason, "CHAT_RATE_LIMITED")


func test_a_new_alliance_begins_with_an_empty_chat() -> void:
	server.add_alliance(ada, "The Den", "DEN")
	server.add_chat_message(ada, FourXChat.ALLIANCE, "One")
	server.set_alliance(ada, "")
	server.add_alliance(ada, "The Den", "DEN")
	assert_eq(server._chat._find_channel(ada, FourXChat.ALLIANCE).messages, [])


func test_a_lower_keep_hides_and_the_next_message_deletes() -> void:
	for number: int in 30:
		server.add_chat_message(ada, FourXChat.WORLD, str(number + 1))
	server.update_pack(ChangedPack.new(FOLDER, {"chat.json": {"world": {"keep": 10}}}))
	assert_eq(_seqs("world/messages").size(), 10)
	server.update_pack(FourXPackFolder.new(FOLDER))
	assert_eq(_seqs("world/messages").size(), 30)
	server.update_pack(ChangedPack.new(FOLDER, {"chat.json": {"world": {"keep": 10}}}))
	server.add_chat_message(ada, FourXChat.WORLD, "31")
	server.update_pack(FourXPackFolder.new(FOLDER))
	assert_eq(_seqs("world/messages").size(), 10)


func _seqs(path: String) -> Array[int]:
	var seqs: Array[int] = []
	for message: Dictionary in _read(path).body.messages:
		var seq: int = message.seq
		seqs.append(seq)
	return seqs


func _read(path: String) -> FourXConnection.Answer:
	var base_id: String = client.account._keeper.find_base().id
	return server._chat.answer(base_id, "chat/" + path)
