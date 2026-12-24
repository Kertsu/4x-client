class_name FourXReportPlayer
extends RefCounted
## Another player in a report, as they were when it happened. They can look different by now.

const JsonRecord := preload("../shared/json_record.gd")

## The server's id of their base, the same as [member FourXMapBase.id].
var base_id: String
var name: String
## The picture they showed, by its id in the content pack.
var avatar: String
## The short name of their alliance. Empty without an alliance, or when that has none.
var alliance_tag: String


static func of(id: String, entry: JsonRecord) -> FourXReportPlayer:
	var player := FourXReportPlayer.new()
	player.base_id = id
	player.name = entry.text("name")
	player.avatar = entry.text("avatar")
	player.alliance_tag = entry.text("allianceTag", "")
	return player


func copy() -> FourXReportPlayer:
	var made := FourXReportPlayer.new()
	made.base_id = base_id
	made.name = name
	made.avatar = avatar
	made.alliance_tag = alliance_tag
	return made
