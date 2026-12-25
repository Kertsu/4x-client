extends "support/client_test.gd"
## A chat and the live line side by side. The server tells that the player is in another alliance,
## and the chat of the alliance follows, also when nothing else on the screen is about alliances.
## Nobody tells of a new message.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const WORLD := FourXChat.WORLD
const ALLIANCE := FourXChat.ALLIANCE

var chat: FourXChat
var ada: String


func before_each() -> void:
	super()
	line.has_live_updates = true
	chat = client.chat
	await client.sign_in()
	ada = server.add_player("Ada")
	_play(3)
	assert_eq(line.heard(), ["hello"])


## Without the news it is up to half a minute, because the refusal holds that long.
func test_shows_the_chat_at_once_to_somebody_who_was_let_in() -> void:
	assert_eq(reasons(chat.missing_for_posting(ALLIANCE, "One")).slice(0, 1), ["NOT_IN_ALLIANCE"])
	line.sent.clear()
	_move_to("The Hall", ["One", "Two"])
	_play(1)
	assert_eq(_texts(), ["One", "Two"])
	assert_eq(line.sent_to("/alliance"), [], "nobody asks for the alliance itself")


func test_empties_the_chat_at_once_of_somebody_who_was_sent_away() -> void:
	_move_to("The Hall", ["One"])
	_play(2)
	server.set_alliance(_own_id(), "")
	_play(1)
	assert_eq(_texts(), [])
	assert_eq(reasons(chat.missing_for_posting(ALLIANCE, "One")).slice(0, 1), ["NOT_IN_ALLIANCE"])


func test_shows_the_chat_of_another_alliance_at_once() -> void:
	for asks_alliance: bool in [false, true]:
		_move_to("The Hall", ["One", "Two"])
		_play(2, asks_alliance)
		assert_eq(_texts(), ["One", "Two"])
		_move_to("The Den", ["Three"])
		_play(1, asks_alliance)
		assert_eq(_texts(), ["Three"])


## The answer about the alliance comes first here, and the read of the chat that waits behind it is
## still good for what it says.
func test_being_let_in_is_one_read_each() -> void:
	_play(1, true)
	line.sent.clear()
	server.answer_delay_seconds = 0.2
	_move_to("The Hall", ["One"])
	for step: int in 40:
		client.alliance.mine()
		chat.messages(ALLIANCE)
		clock.advance(0.05)
	assert_eq(_texts(), ["One"])
	assert_eq(line.sent_to("/alliance").size(), 1)
	assert_eq(_reads_of_chat(), 1)


## The chat can ask for what comes after the last message here before it hears that this was in
## another alliance.
func test_news_of_another_alliance_make_few_reads() -> void:
	_move_to("The Hall", ["One"])
	_play(2, true)
	line.sent.clear()
	var den := server.add_alliance(ada, "The Den", "DEN")
	server.add_chat_message(ada, ALLIANCE, "Two")
	server.set_alliance(_own_id(), den)
	_play(1, true)
	assert_eq(_texts(), ["Two"])
	assert_eq(line.sent_to("/alliance").size(), 1)
	assert_lte(_reads_of_chat(), 3, "one after the last message, the newest page, and a poll")


func test_a_chat_that_nobody_looks_at_is_not_read_for_news() -> void:
	line.sent.clear()
	clock.advance(5)
	_move_to("The Hall", ["One"])
	clock.advance(30)
	assert_eq(_reads_of_chat(), 0)


## Who comes and goes is no news for a chat.
func test_a_member_more_makes_no_chat_old() -> void:
	_move_to("The Hall", ["One"])
	_play(2)
	line.sent.clear()
	line.live.tell("member.joined")
	line.live.tell("announcement.posted")
	clock.advance(0.5)
	chat.messages(ALLIANCE)
	clock.advance(0)
	assert_eq(_reads_of_chat(), 0)


## For longer than a token lasts, with both chats open all the time.
func test_one_line_stays_open_beside_two_chats() -> void:
	_move_to("The Hall", ["One"])
	for minute: int in 40:
		server.add_chat_message(ada, ALLIANCE, str(minute))
		server.add_chat_message(ada, WORLD, str(minute))
		_play(60)
	assert_true(line.is_listening())
	assert_lte(line.listened.size(), 4, "a new one for every token")
	assert_eq(_texts().slice(-1), ["39"])
	assert_eq(_texts().size(), 41)
	assert_eq(ended, [])


func test_a_chat_goes_on_while_the_line_is_gone() -> void:
	_move_to("The Hall", ["One"])
	_play(2)
	line.has_live_updates = false
	line.live.end(1006)
	server.add_chat_message(ada, ALLIANCE, "Two")
	_play(4)
	assert_eq(_texts(), ["One", "Two"])


## The news got lost, so the first thing that is heard after it is a hello.
func test_a_new_line_makes_the_refusal_old() -> void:
	_play(2)
	line.live.end(1006)
	_move_to("The Hall", ["One"])
	while not line.is_listening():
		clock.advance(0.1)
	_play(1.5)
	assert_eq(line.heard(), ["hello"])
	assert_eq(_texts(), ["One"])


## Ada founds an alliance, writes there and takes the player in.
func _move_to(alliance_name: String, texts: Array[String]) -> void:
	var alliance_id := server.add_alliance(ada, alliance_name, alliance_name.right(3).to_upper())
	for text: String in texts:
		server.add_chat_message(ada, ALLIANCE, text)
	server.set_alliance(_own_id(), alliance_id)


## A screen with both chats on it asks four times a second.
func _play(seconds: float, asks_alliance: bool = false) -> void:
	for step: int in ceili(seconds * 4):
		chat.messages(WORLD)
		chat.messages(ALLIANCE)
		if asks_alliance:
			client.alliance.mine()
		clock.advance(0.25)


func _texts() -> Array:
	return chat.messages(ALLIANCE).map(
		func(message: FourXChatMessage) -> String: return message.text
	)


func _reads_of_chat() -> int:
	var is_read := func(request: RequestScript) -> bool:
		return request.path.contains("/chat/alliance/") and not request.is_action()
	return line.sent.filter(is_read).size()


func _own_id() -> String:
	return sessions.find_session("line").base_id
