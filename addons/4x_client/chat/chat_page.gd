extends "../part/part_state.gd"
## Some messages of one channel, as one answer of the server lists them, or why it gives none.

const ChatPage := preload("chat_page.gd")
const JsonRecord := preload("../shared/json_record.gd")

## The most messages that the server puts into one answer.
const MOST_MESSAGES := 50

## Others write, and nobody tells. Short enough for a talk.
const LIFE_MS := 3_000
## A refusal is no news every few seconds.
const REFUSED_LIFE_MS := 30_000

const NOT_ENABLED := "NOT_ENABLED"
const NOT_IN_ALLIANCE := "NOT_IN_ALLIANCE"

## Which channel it is: the id of the world or of the alliance.
var channel_id := ""
## In the order of their `seq`, without a gap.
var messages: Array[FourXChatMessage] = []
## The last `seq` that this answer is about. The next page begins behind it.
var next := 0
## The `seq` of the newest message in the channel. 0 for one in which nobody has written.
var last_seq := 0
## Why there is no such channel for the player. Empty when there is one.
var refusal := ""


static func of(answer: JsonRecord, at_ms: int, own_id: String) -> ChatPage:
	var page := ChatPage.new()
	page.old_from_ms = at_ms + LIFE_MS
	page.channel_id = channel_in(answer)
	page.next = answer.whole_number("next")
	page.last_seq = answer.whole_number("lastSeq")
	for entry: JsonRecord in answer.records("messages"):
		page.messages.append(FourXChatMessage.of(entry, own_id))
	return page


## Null for a refusal that says nothing about the channel.
static func refused(code: String, at_ms: int) -> ChatPage:
	if code not in [NOT_ENABLED, NOT_IN_ALLIANCE]:
		return null

	var page := ChatPage.new()
	page.old_from_ms = at_ms + REFUSED_LIFE_MS
	page.refusal = code
	return page


## The id of the channel that an answer names. A page and a message name it alike.
static func channel_in(answer: JsonRecord) -> String:
	var channel := answer.record("channel")
	var is_alliance := channel.text("kind") == "alliance"
	return channel.text("allianceId" if is_alliance else "worldId")
