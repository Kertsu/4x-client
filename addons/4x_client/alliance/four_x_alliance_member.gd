class_name FourXAllianceMember
extends RefCounted
## A member of a [FourXAlliance], as every player sees them.

const JsonRecord := preload("../shared/json_record.gd")

## The server's id of their base, the same as [member FourXMapBase.id].
var base_id: String
## Whether it is the player.
var is_own: bool
## Since when they are in, by the server's clock in Unix milliseconds.
var joined_ms: int
## What the player calls their base.
var name: String
## What they show of themselves, by the ids in the content pack. The frame is empty for a player
## without one.
var avatar: String
var frame: String
## A few words the player wrote. Empty without them, and in a game that has none.
var motto: String


## `own_id` is the player's base.
static func of(entry: JsonRecord, own_id: String) -> FourXAllianceMember:
	var member := FourXAllianceMember.new()
	member.base_id = entry.text("baseId")
	member.is_own = member.base_id == own_id
	member.joined_ms = entry.moment_ms("joinedAt")

	var profile := entry.record("profile")
	member.name = profile.text("name")
	member.avatar = profile.text("avatar")
	member.frame = profile.text("frame", "")
	member.motto = profile.text("motto", "")
	return member
