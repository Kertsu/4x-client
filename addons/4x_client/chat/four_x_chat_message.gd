class_name FourXChatMessage
extends RefCounted
## What a player wrote in a chat. It never changes.
##
## The name and the looks of the author are those of the moment they wrote it. Text and name are
## plain text of another player, so show each in a [Label] of its own.

const JsonRecord := preload("../shared/json_record.gd")

## The server's id of it.
var id: String:
	get:
		return _id
## Its place in its chat: 1 for the first message there ever was, and one more for each. That is the
## order, and not [member posted_ms]. The chat of another alliance counts from 1 again, so to
## tell two messages apart, compare [member id].
var seq: int:
	get:
		return _seq
## The text as it was written, without the spaces at its ends. It can have several lines.
var text: String:
	get:
		return _text
## When it was written, by the server's clock in Unix milliseconds. With several servers, it can be
## a little earlier than that of the message before.
var posted_ms: int:
	get:
		return _posted_ms
## The server's id of the author's base, the same as [member FourXMapBase.id].
var author_id: String:
	get:
		return _author_id
## Whether the player wrote it.
var is_own: bool:
	get:
		return _is_own
## What the author called their base. For somebody whose account was deleted, the server gives a
## name that says nothing.
var author_name: String:
	get:
		return _author_name
## What the author showed of themselves, by the ids in the content pack. The frame is empty for a
## player without one.
var author_avatar: String:
	get:
		return _author_avatar
var author_frame: String:
	get:
		return _author_frame
## The tag of the alliance the author was in. Empty for none.
var author_tag: String:
	get:
		return _author_tag

var _id: String
var _seq: int
var _text: String
var _posted_ms: int
var _author_id: String
var _is_own: bool
var _author_name: String
var _author_avatar: String
var _author_frame: String
var _author_tag: String


## `own_id` is the base of the player who reads it.
static func of(entry: JsonRecord, own_id: String) -> FourXChatMessage:
	var message := FourXChatMessage.new()
	message._id = entry.text("id")
	message._seq = entry.whole_number("seq")
	message._text = entry.text("text")
	message._posted_ms = entry.moment_ms("postedAt")
	message._author_id = entry.text("authorBaseId")
	message._is_own = message._author_id == own_id

	var author := entry.record("author")
	message._author_name = author.text("name")
	message._author_avatar = author.text("avatar")
	message._author_frame = author.text("frame", "")
	message._author_tag = author.text("allianceTag", "")
	return message
