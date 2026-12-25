extends "support/client_test.gd"
## The chats of the world and of the alliance: what is read for them, and that nothing is missing,
## twice or out of order. The world keeps 60 messages in this pack, and an alliance 500.

const ChangedPack := preload("support/changed_pack.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const WORLD := FourXChat.WORLD
const ALLIANCE := FourXChat.ALLIANCE
const WORLD_PATH := "/chat/world/messages"
const ALLIANCE_PATH := "/chat/alliance/messages"

const PAGE_SIZE := 50
const KEPT_IN_WORLD := 60
const SECONDS_UNTIL_OLD := 3

var chat: FourXChat
var results: Array[FourXResult]
var ada: String
var pack := PACK_FOLDER


func pack_folder() -> String:
	return pack


func before_each() -> void:
	super()
	results = []
	chat = client.chat
	await client.sign_in()
	ada = server.add_player("Ada")
	line.sent.clear()


func after_each() -> void:
	pack = PACK_FOLDER


func test_reads_nothing_for_a_game_that_never_asks() -> void:
	_play(120, client.alliance.mine)
	assert_eq(_reads_of(WORLD_PATH) + _reads_of(ALLIANCE_PATH), 0)
	assert_true(chat.is_open(WORLD))
	assert_eq(_reads_of(WORLD_PATH), 0, "the pack says that")


## What the alliance hears is told to its chat, and that asks the server nothing.
func test_the_chat_makes_nobody_read_the_alliance() -> void:
	await _lead()
	_look(ALLIANCE)
	line.sent.clear()
	_play(120, chat.messages.bind(ALLIANCE))
	assert_eq(line.sent_to("/alliance"), [])
	client.alliance.changed.emit()
	clock.advance(1)
	assert_eq(line.sent_to("/alliance"), [])


func test_reads_only_the_chat_that_somebody_asks_for() -> void:
	server.add_chat_message(ada, WORLD, "One")
	assert_eq(chat.messages(WORLD), [])
	assert_false(chat.is_known(WORLD))
	assert_eq(line.sent, [], "a question sends nothing right away")
	clock.advance(0)
	assert_eq(_texts(), ["One"])
	assert_true(chat.is_known(WORLD))
	assert_eq(_reads_of(ALLIANCE_PATH), 0)


func test_shows_who_wrote_what_and_when() -> void:
	server.set_profile(ada, "second", "border", "", "ADA")
	server.add_chat_message(ada, WORLD, "  Hello\nall ")
	_look()
	var hello := chat.messages(WORLD)[0]
	assert_eq([hello.text, hello.seq, hello.is_own], ["Hello\nall", 1, false])
	assert_eq([hello.author_id, hello.author_name], [ada, "Ada"])
	assert_eq(
		[hello.author_avatar, hello.author_frame, hello.author_tag], ["second", "border", "ADA"]
	)
	assert_eq(hello.posted_ms, server._now_ms())
	assert_ne(hello.id, "")


func test_new_ones_show_within_seconds_while_somebody_looks() -> void:
	_look()
	server.add_chat_message(ada, WORLD, "One")
	var told: Array[Array] = []
	chat.changed.connect(func() -> void: told.append(_texts()))
	_play(SECONDS_UNTIL_OLD + 0.5, chat.messages.bind(WORLD))
	assert_eq(told, [["One"]])


func test_asks_only_for_what_is_new_and_stops_after_the_last_question() -> void:
	server.add_chat_message(ada, WORLD, "One")
	_look()
	line.sent.clear()
	_play(60, chat.messages.bind(WORLD))
	assert_between(line.sent.size(), 15, 20)
	for request: RequestScript in line.sent:
		assert_true(request.path.ends_with(WORLD_PATH + "?after=1"), request.path)
	line.sent.clear()
	clock.advance(1000)
	assert_eq(_reads_of(WORLD_PATH), 0)


func test_reads_on_when_more_than_a_page_is_new() -> void:
	await _lead()
	_look(ALLIANCE)
	_write(170, ALLIANCE)
	line.sent.clear()
	clock.advance(SECONDS_UNTIL_OLD)
	_look(ALLIANCE)
	assert_eq(_texts(ALLIANCE), _up(1, 170))
	assert_eq(_reads_of(ALLIANCE_PATH), 4, "one after the other")


func test_begins_with_the_newest_page() -> void:
	await _lead()
	_write(170, ALLIANCE)
	_look(ALLIANCE)
	assert_eq(_texts(ALLIANCE), _up(121, 170))
	assert_eq(_reads_of(ALLIANCE_PATH), 1)


## The server has forgotten what came next, so the list can't go on.
func test_begins_anew_after_a_gap() -> void:
	_write(5)
	_look()
	for count: int in [KEPT_IN_WORLD + 1, 3 * KEPT_IN_WORLD]:
		_write(count)
		let_phone_sleep(3600)
		_look()
		var newest := server._chat._world.last_seq
		assert_eq(_texts(), _up(newest - PAGE_SIZE + 1, newest))
	assert_true(chat.has_older_messages(WORLD))


## One that the server has dropped is all it takes.
func test_begins_anew_when_a_single_one_is_missing() -> void:
	_write(5)
	_look()
	_write(KEPT_IN_WORLD)
	clock.advance(SECONDS_UNTIL_OLD)
	_look()
	assert_eq(_texts(), _up(6, 65), "none is missing")
	_write(KEPT_IN_WORLD + 1)
	clock.advance(SECONDS_UNTIL_OLD)
	_look()
	assert_eq(_texts(), _up(77, 126))


func test_keeps_no_more_than_the_server() -> void:
	_look()
	for _turn: int in 20:
		_write(30)
		clock.advance(SECONDS_UNTIL_OLD)
		_look()
	assert_eq(_texts(), _up(541, 600))
	assert_false(chat.has_older_messages(WORLD))


func test_older_ones_page_by_page_down_to_the_first() -> void:
	await _lead()
	_write(130, ALLIANCE)
	_look(ALLIANCE)
	for first: int in [31, 1]:
		assert_true(chat.has_older_messages(ALLIANCE))
		assert_true((await chat.older_messages(ALLIANCE)).ok)
		assert_eq(_texts(ALLIANCE), _up(first, 130))
	assert_false(chat.has_older_messages(ALLIANCE))
	line.sent.clear()
	assert_true((await chat.older_messages(ALLIANCE)).ok)
	assert_eq(line.sent, [])


## Before anybody has asked, these are the newest.
func test_older_ones_of_an_unknown_chat_are_the_newest() -> void:
	_write(55)
	assert_true((await chat.older_messages(WORLD)).ok)
	assert_eq(_texts(), _up(6, 55))


func test_two_calls_for_older_ones_wait_for_the_same_page() -> void:
	await _lead()
	_write(200, ALLIANCE)
	_look(ALLIANCE)
	line.sent.clear()
	server.answer_delay_seconds = 1
	_start(chat.older_messages.bind(ALLIANCE))
	_start(chat.older_messages.bind(ALLIANCE))
	clock.advance(1)
	assert_eq([results.size(), results[0].ok, results[1].ok], [2, true, true])
	assert_eq(line.sent.size(), 1)
	assert_eq(_texts(ALLIANCE), _up(101, 200))


## The server drops the older ones while the question is on its way.
func test_older_ones_that_the_server_has_dropped_are_no_hole() -> void:
	_write(KEPT_IN_WORLD)
	_look()
	assert_true(chat.has_older_messages(WORLD))
	line.before_sending = _write.bind(5).unbind(1)
	assert_true((await chat.older_messages(WORLD)).ok)
	line.before_sending = Callable()
	assert_eq(_texts(), _up(6, 60))
	assert_false(chat.has_older_messages(WORLD))

	clock.advance(SECONDS_UNTIL_OLD)
	_look()
	assert_eq(_texts(), _up(6, 65))


## All of them, and many more came. Then nothing here is what the server still has.
func test_older_ones_when_the_server_has_none_of_the_list_any_more() -> void:
	_write(KEPT_IN_WORLD)
	_look()
	line.before_sending = _write.bind(100).unbind(1)
	assert_true((await chat.older_messages(WORLD)).ok)
	line.before_sending = Callable()
	assert_eq(_texts(), _up(11, 60))
	assert_false(chat.has_older_messages(WORLD))
	clock.advance(SECONDS_UNTIL_OLD)
	_look()
	assert_eq(_texts(), _up(111, 160))


func test_the_own_message_is_there_with_the_result() -> void:
	_look()
	line.sent.clear()
	var told: Array[Array] = []
	chat.changed.connect(func() -> void: told.append(_texts()))
	var result := await chat.post(WORLD, " One ")
	assert_true(result.ok, result.reason)
	assert_eq(told, [["One"]])
	assert_true(chat.messages(WORLD)[0].is_own)
	assert_eq(line.sent.size(), 1, "nothing is read for it")

	clock.advance(SECONDS_UNTIL_OLD)
	_look()
	assert_eq(_texts(), ["One"], "the next read doesn't bring it twice")


func test_the_own_message_is_there_when_nobody_has_looked_before() -> void:
	_write(3)
	assert_true((await chat.post(WORLD, "One")).ok)
	assert_eq(_texts(), ["1", "2", "3", "One"])


func test_others_who_wrote_just_before_leave_no_hole() -> void:
	await _lead()
	_look(ALLIANCE)
	_write(70, ALLIANCE)
	assert_true((await chat.post(ALLIANCE, "One")).ok)
	assert_eq(_texts(ALLIANCE), _up(1, 70) + ["One"])


## The answer comes, and the read of what was before it doesn't.
func test_a_message_that_leaves_a_hole_waits_for_the_others() -> void:
	_look()
	_write(2)
	line.silent_path = "?after=0"
	_start(chat.post.bind(WORLD, "One"))
	clock.advance(10)
	assert_eq(_texts(), [])
	assert_eq(results, [])
	clock.advance(25)
	assert_true(results[0].ok, "it was posted")
	line.silent_path = ""
	_play(20, chat.messages.bind(WORLD))
	assert_eq(_texts(), ["1", "2", "One"])


func test_no_lost_answer_posts_twice() -> void:
	_look()
	line.lost_answers = 1
	_start(chat.post.bind(WORLD, "One"))
	_play(10, chat.messages.bind(WORLD))
	assert_true(results[0].ok)
	assert_eq(_texts(), ["One"])
	var keys := line.sent_to(WORLD_PATH).filter(_is_post).map(
		func(request: RequestScript) -> String: return request.key
	)
	assert_eq([keys.size(), keys[0]], [2, keys[1]])


## No answer ever comes, but the message is there. The player sees it, and doesn't write it again.
func test_a_message_without_an_answer_shows_all_the_same() -> void:
	_look()
	line.lost_answers = 1000
	_start(chat.post.bind(WORLD, "One"))
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.lost_answers = 0
	_play(20, chat.messages.bind(WORLD))
	assert_eq(_texts(), ["One"])


func test_the_wait_counts_from_the_own_message() -> void:
	assert_eq(chat.time_to_post(WORLD), 0.0)
	assert_true((await chat.post(WORLD, "One")).ok)
	server.add_chat_message(ada, WORLD, "Two")
	clock.advance(3.5)
	assert_almost_eq(chat.time_to_post(WORLD), 6.5, 0.01)
	var missing := chat.missing_for_posting(WORLD, "Three")
	assert_eq([reasons(missing), missing[0].needed], [["CHAT_RATE_LIMITED"], 7])
	assert_eq(chat.time_to_post(ALLIANCE), 0.0)
	clock.advance(6.5)
	assert_eq([chat.time_to_post(WORLD), chat.missing_for_posting(WORLD, "Three")], [0.0, []])


## Many others have written since, and nothing says when the player did.
func test_a_refusal_for_the_wait_reads_what_can_tell() -> void:
	assert_true((await chat.post(WORLD, "One")).ok)
	restart()
	chat = client.chat
	await client.sign_in()
	assert_eq(chat.time_to_post(WORLD), 0.0)
	assert_eq((await chat.post(WORLD, "Two")).reason, "CHAT_RATE_LIMITED")
	assert_almost_eq(chat.time_to_post(WORLD), 10.0, 0.1)


## Until the base is read again, the client's time is late by the sleep.
func test_the_wait_is_right_after_a_sleep() -> void:
	_look()
	clock.advance(1)
	let_phone_sleep(300)
	assert_true((await chat.post(WORLD, "One")).ok)
	clock.advance(0)
	assert_almost_eq(chat.time_to_post(WORLD), 10.0, 0.1)


## The answer that comes in the end is about the last alliance. The base is read for the time, and a
## read of the alliance that waited goes with it and says that there is another one.
func test_a_message_to_the_last_alliance_whose_answer_was_lost() -> void:
	await _lead()
	let_phone_sleep(300)
	line.lost_answers = 1
	_start(chat.post.bind(ALLIANCE, "One"))
	_move_to_den(2)
	client.alliance.mine()
	clock.advance(5)
	assert_true(results[0].ok)
	_look(ALLIANCE)
	assert_eq(_texts(ALLIANCE), ["den 1", "den 2"])


## After a sleep the base is read for the time, and a server inside the game answers at once.
func test_a_game_leaves_when_it_hears_of_the_base_that_is_read_for_the_time() -> void:
	let_phone_sleep(300)
	client.base_changed.connect(client.sign_out)
	assert_true((await chat.post(WORLD, "One")).ok)
	clock.advance(1)
	assert_false(client.is_signed_in())
	assert_eq(chat.messages(WORLD), [])


## The player's own is so old that only an older page has it.
func test_the_wait_counts_from_an_own_message_on_an_older_page() -> void:
	server.add_chat_message(_own_id(), WORLD, "mine")
	_write(55)
	_look()
	assert_eq(chat.time_to_post(WORLD), 0.0)
	assert_true((await chat.older_messages(WORLD)).ok)
	assert_almost_eq(chat.time_to_post(WORLD), 10.0, 0.1)


func test_answers_that_can_not_be_read() -> void:
	_write(55)
	_look()
	for message: Dictionary in server._chat._world.messages:
		message.erase("author")
	assert_eq((await chat.older_messages(WORLD)).reason, FourXResult.ANSWER_UNREADABLE)
	assert_eq(_texts(), _up(6, 55), "the list stays as it was")

	server._chat._world.view = {"kind": "world"}
	assert_eq((await chat.post(WORLD, "One")).reason, FourXResult.ANSWER_UNREADABLE)


func test_says_what_the_base_still_needs() -> void:
	await _lead(false)
	client.vip.level()
	_look(ALLIANCE)
	var missing := chat.missing_for_posting(ALLIANCE, "One")
	assert_eq(reasons(missing), ["CHAT_REQUIREMENTS_NOT_MET", "CHAT_REQUIREMENTS_NOT_MET"])
	assert_eq([missing[0].any_of[0].id, missing[0].any_of[0].level], ["hall", 2])
	assert_eq([missing[1].any_of, missing[1].needed], [[], 1])
	assert_eq((await chat.post(ALLIANCE, "One")).reason, "CHAT_REQUIREMENTS_NOT_MET")

	server.set_level("hall", 2)
	server.set_vip_level(1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_play(2, client.vip.level)
	assert_eq(chat.missing_for_posting(ALLIANCE, "One"), [])


func test_only_the_server_knows_a_level_that_was_not_read() -> void:
	line.failing_path = "/vip"
	restart()
	chat = client.chat
	await client.sign_in()
	await _lead(false)
	_look(ALLIANCE)
	assert_eq(chat.missing_for_posting(ALLIANCE, "One").size(), 1, "the level of the hall")


func test_in_no_alliance_it_asks_once_in_a_while() -> void:
	_look(ALLIANCE)
	assert_true(chat.is_known(ALLIANCE))
	assert_eq(chat.messages(ALLIANCE), [])
	assert_eq(chat.has_older_messages(ALLIANCE), false)
	assert_eq(reasons(chat.missing_for_posting(ALLIANCE, "One"))[0], "NOT_IN_ALLIANCE")
	assert_eq((await chat.older_messages(ALLIANCE)).reason, "NOT_IN_ALLIANCE")
	line.sent.clear()
	_play(120, chat.messages.bind(ALLIANCE))
	assert_between(_reads_of(ALLIANCE_PATH), 3, 5)


## Leaving is an order of the player's, so nothing of the old chat is left with its result.
func test_leaving_the_alliance_empties_its_chat_at_once() -> void:
	await _lead()
	_write(3, ALLIANCE)
	_look(ALLIANCE)
	assert_eq(_texts(ALLIANCE).size(), 3)
	assert_true((await client.alliance.leave()).ok)
	assert_eq(chat.messages(ALLIANCE), [])
	clock.advance(0)
	assert_eq(reasons(chat.missing_for_posting(ALLIANCE, "One"))[0], "NOT_IN_ALLIANCE")


func test_a_new_alliance_shows_its_chat_as_soon_as_the_client_knows_it() -> void:
	_look(ALLIANCE)
	var den := server.add_alliance(ada, "The Den", "DEN")
	server.add_chat_message(ada, ALLIANCE, "One")
	server.set_alliance(_own_id(), den)
	client.alliance.mine()
	clock.advance(30)
	client.alliance.mine()
	clock.advance(0)
	_look(ALLIANCE)
	assert_eq(_texts(ALLIANCE), ["One"])


func test_news_of_the_same_alliance_leave_the_list_alone() -> void:
	await _lead()
	_write(3, ALLIANCE)
	_look(ALLIANCE)
	line.sent.clear()
	clock.advance(30)
	client.alliance.mine()
	clock.advance(0)
	assert_eq(line.sent_to("/alliance").size(), 1)
	assert_eq(_texts(ALLIANCE), ["1", "2", "3"])


## The chat finds out before the alliance does.
func test_another_alliance_begins_another_list() -> void:
	await _lead()
	_write(3, ALLIANCE)
	_look(ALLIANCE)
	_move_to_den(60)
	clock.advance(SECONDS_UNTIL_OLD)
	_look(ALLIANCE)
	assert_eq([_texts(ALLIANCE)[0], _texts(ALLIANCE).size()], ["den 11", 50])
	_look_at_alliance_later()
	assert_eq(_texts(ALLIANCE).size(), 50, "the alliance says the same now")


## The older ones of the last alliance are still on their way.
func test_a_late_answer_about_another_alliance_changes_nothing() -> void:
	await _lead()
	_write(60, ALLIANCE)
	_look(ALLIANCE)
	line.seconds_back = 2
	_start(chat.older_messages.bind(ALLIANCE))
	line.seconds_back = 0
	_move_to_den(1)
	chat._rooms[ALLIANCE].follow_alliance(client.alliance.mine().id + "x")
	clock.advance(2)
	assert_eq(results[0].reason, "NOT_IN_ALLIANCE")
	line.sent.clear()
	_look(ALLIANCE)
	assert_eq(_texts(ALLIANCE), ["den 1"])
	assert_eq(_reads_of(ALLIANCE_PATH), 1, "the list was about nothing else in between")


## Now the answer to the question for older ones is about the new one.
func test_older_ones_never_come_from_another_alliance() -> void:
	await _lead()
	_write(60, ALLIANCE)
	_look(ALLIANCE)
	_move_to_den(60)
	assert_eq((await chat.older_messages(ALLIANCE)).reason, "NOT_IN_ALLIANCE")
	assert_eq(chat.messages(ALLIANCE), [])
	clock.advance(SECONDS_UNTIL_OLD)
	_look(ALLIANCE)
	assert_eq(_texts(ALLIANCE).slice(0, 1), ["den 11"])


func test_a_post_shows_the_chat_of_the_alliance_it_went_to() -> void:
	await _lead()
	_write(3, ALLIANCE)
	_look(ALLIANCE)
	_move_to_den(1)
	assert_true((await chat.post(ALLIANCE, "One")).ok)
	assert_eq(_texts(ALLIANCE), ["den 1", "One"])


## The list of the alliance still waits to ask for what came after "3" when the post is answered.
func test_a_read_that_waited_does_not_begin_the_list_of_another_alliance() -> void:
	for count: int in [1, 60]:
		await before_each()
		await _lead()
		_write(3, ALLIANCE)
		_look(ALLIANCE)
		_move_to_den(count)
		server.answer_delay_seconds = 0.5
		clock.advance(10)
		chat.messages(WORLD)
		chat.messages(ALLIANCE)
		clock.advance(0.1)
		_start(chat.post.bind(ALLIANCE, "One"))
		while results.is_empty():
			clock.advance(0.1)
		assert_true(results[0].ok)
		assert_eq(_texts(ALLIANCE).size(), mini(count + 1, PAGE_SIZE))
		assert_eq(_texts(ALLIANCE).slice(-1), ["One"])


func test_older_ones_can_be_asked_for_while_the_alliance_is_read() -> void:
	await _lead()
	_write(3, ALLIANCE)
	await _come_back()
	server.answer_delay_seconds = 0.5
	client.alliance.mine()
	clock.advance(0)
	_start(chat.older_messages.bind(ALLIANCE))
	clock.advance(3)
	assert_true(results[0].ok, results[0].reason)
	assert_eq(_texts(ALLIANCE), ["1", "2", "3"])


func test_opening_the_alliance_and_its_chat_reads_each_once() -> void:
	await _lead()
	_write(3, ALLIANCE)
	await _come_back()
	line.sent.clear()
	server.answer_delay_seconds = 0.5
	client.alliance.mine()
	chat.messages(ALLIANCE)
	clock.advance(2)
	assert_eq(_texts(ALLIANCE), ["1", "2", "3"])
	assert_eq(_reads_of(ALLIANCE_PATH), 1)


## The refusal is from before somebody let the player in.
func test_older_ones_after_a_refusal() -> void:
	_look(ALLIANCE)
	_move_to_den(1)
	var told: Array[Array] = []
	chat.changed.connect(func() -> void: told.append(_texts(ALLIANCE)))
	var result := await chat.older_messages(ALLIANCE)
	assert_true(result.ok, result.reason)
	assert_eq(told, [["den 1"]])


## Nobody asks the alliance, so only the chat finds out.
func test_a_refusal_ends_when_the_player_is_let_in() -> void:
	_look(ALLIANCE)
	assert_has(reasons(chat.missing_for_posting(ALLIANCE, "One")), "NOT_IN_ALLIANCE")
	_move_to_den(1)
	clock.advance(31)
	_look(ALLIANCE)
	assert_eq(_texts(ALLIANCE), ["den 1"])
	assert_does_not_have(reasons(chat.missing_for_posting(ALLIANCE, "One")), "NOT_IN_ALLIANCE")


## The first call waits behind a read of the alliance, or of its chat, which says that it is another
## one.
func test_older_ones_of_another_alliance_do_not_wait_for_the_last_one() -> void:
	for asks_alliance: bool in [true, false]:
		await before_each()
		await _lead()
		_write(60, ALLIANCE)
		_look(ALLIANCE)
		_move_to_den(3)
		clock.advance(30)
		server.answer_delay_seconds = 0.5
		if asks_alliance:
			client.alliance.mine()
		else:
			chat.messages(ALLIANCE)
		clock.advance(0)
		_start(chat.older_messages.bind(ALLIANCE))
		clock.advance(0.6)
		assert_eq([results, chat._rooms[ALLIANCE]._log.messages], [[], []])
		_start(chat.older_messages.bind(ALLIANCE))
		clock.advance(3)
		var worked := results.map(func(result: FourXResult) -> bool: return result.ok)
		assert_eq(worked, [false, true])
		assert_eq(_texts(ALLIANCE), ["den 1", "den 2", "den 3"])


func test_a_refused_post_tells_that_the_alliance_is_gone() -> void:
	await _lead()
	_write(3, ALLIANCE)
	_look(ALLIANCE)
	server.set_alliance(_own_id(), "")
	var told: Array[Array] = []
	chat.changed.connect(func() -> void: told.append(_texts(ALLIANCE)))
	assert_eq((await chat.post(ALLIANCE, "One")).reason, "NOT_IN_ALLIANCE")
	assert_eq(told, [[]])


func test_without_a_connection_the_list_stays() -> void:
	_write(55)
	_look()
	line.is_cut = true
	_start(chat.older_messages.bind(WORLD))
	_play(31, chat.messages.bind(WORLD))
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(_texts(), _up(6, 55))
	line.is_cut = false
	_write(1)
	_play(20, chat.messages.bind(WORLD))
	assert_eq(_texts(), _up(6, 56))
	assert_true((await chat.older_messages(WORLD)).ok)
	assert_eq(_texts(), _up(1, 56))


func test_a_pack_without_chat_has_none() -> void:
	pack = "res://tests/content_with_ranks"
	await before_each()
	for kind: String in [WORLD, ALLIANCE, "direct", ""]:
		assert_false(chat.is_open(kind))
		assert_eq(chat.messages(kind), [])
		assert_false(chat.has_older_messages(kind))
		assert_eq(reasons(chat.missing_for_posting(kind, "One")), ["NOT_ENABLED"])
		assert_eq((await chat.older_messages(kind)).reason, "NOT_ENABLED")
		assert_eq(chat.time_to_post(kind), 0.0)
	assert_false(chat.is_known(WORLD))
	assert_true(chat.is_known(), "there is nothing to know")
	clock.advance(10)
	assert_eq(line.sent, [])
	assert_eq((await chat.post(WORLD, "One")).reason, "NOT_ENABLED")
	assert_eq((await chat.post("direct", "One")).reason, "NOT_ENABLED")


func test_a_server_without_the_chat_of_the_game_says_so() -> void:
	server.update_pack(ChangedPack.new(PACK_FOLDER, {"chat.json": null}))
	_look()
	assert_eq(reasons(chat.missing_for_posting(WORLD, "One")), ["NOT_ENABLED"])
	line.sent.clear()
	_play(60, chat.messages.bind(WORLD))
	assert_between(line.sent.size(), 1, 2)


func test_a_new_pack_closes_changes_and_opens_a_chat() -> void:
	super.before_each()
	var player := FourXClient.new(server, FourXServerPack.new(PACK_FOLDER), null, clock)
	add_child_autofree(player)
	await player.sign_in()
	chat = player.chat
	ada = server._last_player.base.id
	_write(50)
	_look()
	server.update_pack(_pack_with({"world": {"maxLength": 3, "keep": 20}}))
	_play(5, chat.messages.bind(WORLD))
	assert_eq(reasons(chat.missing_for_posting(WORLD, "four")), ["CHAT_TEXT_TOO_LONG"])
	assert_eq(_texts(), _up(31, 50))
	assert_false(chat.has_older_messages(WORLD))
	assert_false(chat.is_open(ALLIANCE))

	# Nobody looks while it closes, so no refusal says so.
	server.update_pack(_pack_with({"alliance": {}}))
	clock.advance(5)
	assert_eq([chat.is_open(WORLD), chat.is_open(ALLIANCE)], [false, true])
	assert_eq(chat.messages(WORLD), [])

	# Nobody has written in between, so the server still has them all.
	server.update_pack(_pack_with({"world": {}}))
	_play(5, chat.messages.bind(WORLD))
	assert_eq(_texts(), _up(1, 50))


## The new pack is in before the answer is.
func test_older_ones_of_a_chat_that_closes_in_the_meantime() -> void:
	for is_known: bool in [true, false]:
		super.before_each()
		results = []
		var player := FourXClient.new(server, FourXServerPack.new(PACK_FOLDER), null, clock)
		add_child_autofree(player)
		await player.sign_in()
		chat = player.chat
		ada = server._last_player.base.id
		_write(55)
		if is_known:
			_look()
		var room := chat._rooms[WORLD]
		server.answer_delay_seconds = 1
		_start(chat.older_messages.bind(WORLD))
		player._pack.replace_with(Pack.new(_pack_with({"alliance": {}})))
		clock.advance(1)
		assert_eq(results[0].reason, "NOT_ENABLED")
		assert_eq([chat.messages(WORLD), room._newest], [[], null])


func test_knows_nothing_without_a_player() -> void:
	super.before_each()
	chat = client.chat
	await client.sign_in()
	ada = _own_id()
	_write(3)
	_look()
	client.sign_out()
	for kind: String in [WORLD, ALLIANCE]:
		assert_eq([chat.messages(kind), chat.is_known(kind)], [[], false])
		assert_eq(reasons(chat.missing_for_posting(kind, "One")), [FourXResult.NOT_SIGNED_IN])
		assert_eq((await chat.post(kind, "One")).reason, FourXResult.NOT_SIGNED_IN)
		assert_eq((await chat.older_messages(kind)).reason, FourXResult.NOT_SIGNED_IN)
	assert_false(chat.is_known())
	assert_eq(chat.time_to_post(WORLD), 0.0)
	await client.sign_in()
	assert_eq(chat.messages(WORLD), [])
	_look()
	assert_eq(_texts(), ["1", "2", "3"])
	assert_false(chat.messages(WORLD)[0].is_own)


func test_is_known_without_a_kind_is_about_both() -> void:
	_look()
	assert_false(chat.is_known())
	clock.advance(0)
	assert_true(chat.is_known())


func test_what_a_game_gets_is_its_own() -> void:
	_write(2)
	_look()
	chat.messages(WORLD).clear()
	assert_eq(_texts(), ["1", "2"])


## Whatever waits, nothing holds what the client had.
func test_a_freed_client_leaves_no_chat_behind() -> void:
	await _lead()
	_look()
	_look(ALLIANCE)
	await chat.post(WORLD, "One")
	var rooms := chat._rooms.values().map(func(room: RefCounted) -> WeakRef: return weakref(room))
	var part: WeakRef = weakref(chat)
	chat = null
	client.free()
	assert_true(part.get_ref() == null)
	assert_eq(rooms.map(func(room: WeakRef) -> Object: return room.get_ref()), [null, null])


func _come_back() -> void:
	restart()
	chat = client.chat
	await client.sign_in()
	clock.advance(1)


func _lead(can_write: bool = true) -> void:
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	server.set_alliance(ada, client.alliance.mine().id)
	if can_write:
		server.set_level("hall", 2)
		server.set_vip_level(1)


## Ada founds another alliance, writes as many there, and takes the player in.
func _move_to_den(count: int) -> void:
	var den := server.add_alliance(ada, "The Den", "DEN")
	for number: int in count:
		server.add_chat_message(ada, ALLIANCE, "den %d" % (number + 1))
	server.set_alliance(_own_id(), den)


## Ada writes as many, and each says which one of this chat it is.
func _write(count: int, kind: String = WORLD) -> void:
	for number: int in count:
		var channel := server._chat._find_channel(ada, kind)
		server.add_chat_message(ada, kind, str(channel.last_seq + 1))


func _look(kind: String = WORLD) -> void:
	chat.messages(kind)
	clock.advance(0)


func _look_at_alliance_later() -> void:
	clock.advance(30)
	client.alliance.mine()
	clock.advance(0)
	_look(ALLIANCE)


func _texts(kind: String = WORLD) -> Array:
	return chat.messages(kind).map(func(message: FourXChatMessage) -> String: return message.text)


func _up(oldest: int, newest: int) -> Array:
	return range(oldest, newest + 1).map(func(number: int) -> String: return str(number))


## Lets time pass while a screen asks four times a second.
func _play(seconds: float, ask: Callable) -> void:
	for step: int in ceili(seconds * 4):
		ask.call()
		clock.advance(0.25)


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _reads_of(path: String) -> int:
	var is_read := func(request: RequestScript) -> bool:
		return request.path.get_slice("?", 0).ends_with(path) and not request.is_action()
	return line.sent.filter(is_read).size()


func _is_post(request: RequestScript) -> bool:
	return request.is_action()


func _pack_with(kinds: Dictionary) -> ChangedPack:
	return ChangedPack.new(PACK_FOLDER, {"chat.json": kinds})


func _own_id() -> String:
	return sessions.find_session("line").base_id
