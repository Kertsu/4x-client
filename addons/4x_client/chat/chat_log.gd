extends RefCounted
## The messages of one channel that the client knows, put together from answers of different times.
##
## They have no gap: between the first and the last one, all are here. That is what `take_newer` and
## `take_older` keep up, and `seq` tells them. The server forgets old ones, so after a long time it
## can have nothing any more that comes right after the last one here. Then the list begins anew.

const ChatPage := preload("chat_page.gd")
const ChatRules := preload("chat_rules.gd")

const AFTER := "?after=%d"

## Empty until the server has named it.
var channel_id := ""
## In the order of their `seq`.
var messages: Array[FourXChatMessage] = []
## Whether the server has told of the newest ones.
var is_known := false
## Why the player has no such channel, in the server's words. Empty for one that is there.
var refusal := ""
## When the player wrote here last, as far as the client knows.
var last_post_ms := ChatRules.NEVER_MS

## The newest there is, as far as the client knows.
var _last_seq := 0
## The server has none older than this one.
var _oldest_seq := 1
## Whether the server has lost what comes after the last one, so that only the newest page helps.
var _begins_anew := false


## What the next read asks for: what comes after the last message, or the newest page.
func query() -> String:
	return AFTER % _end() if is_known and not _begins_anew else ""


## Whether the server still has older ones, when it keeps the newest `keep`.
func has_older(keep: int) -> bool:
	return not messages.is_empty() and _first() > maxi(_oldest_seq, _last_seq - keep + 1)


## Behind which message the page begins that ends right before the first one here.
func older_after() -> int:
	return maxi(0, _first() - 1 - ChatPage.MOST_MESSAGES)


## Takes in an answer about what is new. Gives whether there is more to read right now.
func take_newer(page: ChatPage, keep: int) -> bool:
	_last_seq = maxi(_last_seq, page.last_seq)
	var is_empty := page.messages.is_empty()
	var follows := is_known and (is_empty or page.messages[0].seq <= _end() + 1)
	if not follows:
		if page.next < page.last_seq or (is_empty and page.last_seq > 0):
			# In the middle of what came since. The newest page is what the player wants to see.
			var is_asked_for := query() == ""
			_begins_anew = true
			return not is_asked_for
		messages = []
		_oldest_seq = 1

	is_known = true
	_begins_anew = false
	var end := _end()
	_append(page.messages, keep)
	return _end() > end and _end() < _last_seq


## Takes in the player's own new message. False when others wrote before it that aren't here yet.
## Then it comes with them.
func take_own(message: FourXChatMessage, keep: int) -> bool:
	last_post_ms = maxi(last_post_ms, message.posted_ms)
	_last_seq = maxi(_last_seq, message.seq)
	if not is_known or _begins_anew or message.seq > _end() + 1:
		return false

	_append([message], keep)
	return true


## Takes in the page behind `after`. False when it doesn't fit any more, because the list has begun
## anew in the meantime.
func take_older(page: ChatPage, after: int) -> bool:
	var first := _first()
	if page.messages.is_empty() or page.messages[-1].seq < first - 1:
		if older_after() != after:
			return false
		# Nobody has what is missing in between.
		_oldest_seq = first
		return true

	var older := page.messages.filter(
		func(message: FourXChatMessage) -> bool: return message.seq < first
	)
	_note_own(older)
	messages.assign(older + messages)
	if page.messages[0].seq > after + 1:
		_oldest_seq = _first()
	return true


## The `seq` of the last one here, or 0 in a channel without any.
func _end() -> int:
	return 0 if messages.is_empty() else messages[-1].seq


func _first() -> int:
	return messages[0].seq


## Leaves out those that are here, and forgets what the server doesn't keep either.
func _append(newer: Array[FourXChatMessage], keep: int) -> void:
	_note_own(newer)
	var end := _end()
	for message: FourXChatMessage in newer:
		if message.seq > end:
			messages.append(message)
	if messages.size() > keep:
		messages = messages.slice(-keep)


func _note_own(added: Array[FourXChatMessage]) -> void:
	for message: FourXChatMessage in added:
		if message.is_own:
			last_post_ms = maxi(last_post_ms, message.posted_ms)
