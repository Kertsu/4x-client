class_name FourXAlliance
extends RefCounted
## A group of players who don't fight each other, as it was when the server last told. It doesn't
## change: ask [member FourXClient.alliance] again for a newer one. That one answers from it too, so
## only read it.

const JsonRecord := preload("../shared/json_record.gd")

## The server's id of the alliance.
var id: String
## No other alliance of the same world has this name.
var name: String
## The short name that the map shows with every member. Empty in a game without tags, and for an
## alliance from before the game had them.
var tag: String
## Empty until its leader has written one.
var description: String
## The base of the member who leads it.
var leader_id: String
## Everybody who is in, also the player. Whoever has been in longest comes first.
var members: Array[FourXAllianceMember] = []


## `own_id` is the player's base.
static func of(entry: JsonRecord, own_id: String) -> FourXAlliance:
	var alliance := FourXAlliance.new()
	alliance.id = entry.text("id")
	alliance.name = entry.text("name")
	alliance.tag = entry.text("tag", "")
	alliance.description = entry.text("description")
	alliance.leader_id = entry.text("leaderBaseId")
	for member: JsonRecord in entry.records("members"):
		alliance.members.append(FourXAllianceMember.of(member, own_id))
	return alliance
