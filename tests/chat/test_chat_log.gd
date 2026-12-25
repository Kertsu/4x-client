extends GutTest
## One list of messages from answers that come at any time and about any part of a chat.

const ChatLog := preload("res://addons/4x_client/chat/chat_log.gd")
const ChatPage := preload("res://addons/4x_client/chat/chat_page.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")

const KEEP := 200
const NOON_MS := 1_767_268_800_000

var chat: ChatLog


func before_each() -> void:
	chat = ChatLog.new()
	chat.take_newer(_page(101, 150, 150), KEEP)


## Others wrote 151 and 152, and nobody has read them yet. The player waits all the same.
func test_an_own_message_behind_a_hole_is_left_out_and_starts_the_wait() -> void:
	assert_false(chat.take_own(_message(153, "me"), KEEP))
	assert_eq(_seqs(), range(101, 151))
	assert_eq(chat.last_post_ms, NOON_MS)
	assert_eq(chat.query(), "?after=150")
	assert_false(chat.take_newer(_page(151, 153, 153), KEEP), "that is all")
	assert_eq(_seqs(), range(101, 154))


func test_an_own_message_that_a_read_has_brought_already_is_there_once() -> void:
	chat.take_newer(_page(151, 153, 153), KEEP)
	assert_true(chat.take_own(_message(152, "me"), KEEP))
	assert_eq(_seqs(), range(101, 154))


## The list has begun anew while older ones of the last one were on their way.
func test_an_older_page_that_does_not_reach_the_list_is_left_out() -> void:
	var after := chat.older_after()
	chat.take_newer(_page(401, 450, 450), KEEP)
	assert_false(chat.take_older(_page(51, 100, 450), after))
	assert_eq(_seqs(), range(401, 451))
	assert_true(chat.has_older(KEEP), "the right ones can still come")
	assert_true(chat.take_older(_page(351, 400, 450), chat.older_after()))
	assert_eq(_seqs(), range(351, 451))


## Otherwise the client would ask for the same page forever.
func test_an_older_page_that_can_never_fit_ends_the_search() -> void:
	assert_true(chat.has_older(KEEP))
	for page: ChatPage in [_page(0, -1, 150), _page(20, 40, 150)]:
		before_each()
		assert_true(chat.take_older(page, chat.older_after()))
		assert_eq(_seqs(), range(101, 151))
		assert_false(chat.has_older(KEEP))


func test_a_page_from_the_middle_after_a_gap_asks_for_the_newest() -> void:
	assert_true(chat.take_newer(_page(300, 349, 499), KEEP))
	assert_eq(_seqs(), range(101, 151), "until the newest are there")
	assert_eq(chat.query(), "")
	assert_false(chat.take_own(_message(500, "me"), KEEP), "the end isn't known")
	assert_false(chat.take_newer(_page(451, 500, 500), KEEP))
	assert_eq(_seqs(), range(451, 501))


## No engine answers like this. Asking again at once would never end.
func test_a_newest_page_that_is_not_the_newest_is_no_reason_to_ask_at_once() -> void:
	for page: ChatPage in [_page(1, 50, 90), _page(0, -1, 90)]:
		chat = ChatLog.new()
		assert_false(chat.take_newer(page, KEEP))
		assert_false(chat.is_known)
		assert_eq(chat.query(), "")


func test_the_first_page_begins_at_the_first_message() -> void:
	assert_eq(chat.older_after(), 50)
	chat.take_older(_page(51, 100, 150), 50)
	chat.take_older(_page(31, 80, 150), 0)
	assert_eq(chat.older_after(), 0)


## The messages from `first` to `last` of a chat whose newest one is `newest`.
func _page(first: int, last: int, newest: int) -> ChatPage:
	var page := ChatPage.new()
	for seq: int in range(first, last + 1):
		page.messages.append(_message(seq, "ada"))
	page.next = last
	page.last_seq = newest
	return page


func _message(seq: int, author_id: String) -> FourXChatMessage:
	var entry := {
		"id": str(seq),
		"seq": seq,
		"text": str(seq),
		"postedAt": "2026-01-01T12:00:00.000Z",
		"authorBaseId": author_id,
		"author": {"name": author_id, "avatar": "first", "frame": null, "allianceTag": null},
	}
	return FourXChatMessage.of(JsonRecord.of(entry, "", []), "me")


func _seqs() -> Array:
	return chat.messages.map(func(message: FourXChatMessage) -> int: return message.seq)
