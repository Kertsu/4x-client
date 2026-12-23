class_name FourXAnnouncement
extends RefCounted
## What somebody wrote to everybody in the player's alliance, as it was when the server last told.
## It doesn't change: ask [method FourXAlliances.announcements] again for what is there now.

const JsonRecord := preload("../shared/json_record.gd")

## The server's id of it.
var id: String
## The text as it was written, without the spaces at its ends. It can have several lines. It is
## plain text of another player, so show it in a [Label], or in a [RichTextLabel] only without
## BBCode.
var text: String
## When it was written, by the server's clock in Unix milliseconds.
var posted_ms: int
## The server's id of the author's base, the same as [member FourXAllianceMember.base_id]. They can
## have left the alliance since.
var author_id: String
## Whether the player wrote it.
var is_own: bool
## What the author calls their base now. For somebody who isn't in the alliance any more, the server
## tells it a moment after the announcement. Until then this and the two below are empty.
var author_name: String
## What the author shows of themselves, by the ids in the content pack. The frame is empty for a
## player without one.
var author_avatar: String
var author_frame: String


## Without what the author shows, which the answer doesn't have.
static func of(entry: JsonRecord) -> FourXAnnouncement:
	var announcement := FourXAnnouncement.new()
	announcement.id = entry.text("id")
	announcement.text = entry.text("text")
	announcement.posted_ms = entry.moment_ms("postedAt")
	announcement.author_id = entry.text("authorBaseId")
	return announcement


## The same announcement for the player with the base `own_id`, by an author of this name and looks.
func seen_by(own_id: String, name: String, avatar: String, frame: String) -> FourXAnnouncement:
	var seen := FourXAnnouncement.new()
	seen.id = id
	seen.text = text
	seen.posted_ms = posted_ms
	seen.author_id = author_id
	seen.is_own = author_id == own_id
	seen.author_name = name
	seen.author_avatar = avatar
	seen.author_frame = frame
	return seen
