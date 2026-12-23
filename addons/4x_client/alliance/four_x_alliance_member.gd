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
## Their rank, by its id in the content pack. Empty for the leader, who is above all ranks, in a
## game without ranks, and for a member from before the game had them. That one counts as the lowest
## rank, and may do nothing until the leader gives them one.
var rank_id: String
## Their title, by its id in the content pack. Empty without one.
var title_id: String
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
	member.rank_id = entry.text("rankId", "")
	member.title_id = entry.text("titleId", "")

	var profile := entry.record("profile")
	member.name = profile.text("name")
	member.avatar = profile.text("avatar")
	member.frame = profile.text("frame", "")
	member.motto = profile.text("motto", "")
	return member
