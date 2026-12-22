class_name FourXMapBase
extends RefCounted
## A base on the map, as every player sees it.

const JsonRecord := preload("../shared/json_record.gd")

## The server's id of the base. It stays the same when the player changes their name.
var id: String
## Whether it is the player's own.
var is_own: bool
## The tiles it stands on.
var tiles: Rect2i
## What the player calls it. No other base of the same world has this name.
var name: String
## What the player shows of themselves, by the ids in the content pack. The frame is empty for a
## base without one.
var avatar: String
var frame: String
## A few words the player wrote. Empty without them, and in a game that has none.
var motto: String
## The short name of the base's alliance. Empty without an alliance, or when that has none.
var alliance_tag: String


## `size` is how many tiles a base stands on in both directions.
static func of(entry: JsonRecord, size: int, own_id: String) -> FourXMapBase:
	var base := FourXMapBase.new()
	base.id = entry.text("id")
	base.is_own = base.id == own_id
	base.tiles = Rect2i(entry.whole_number("x"), entry.whole_number("y"), size, size)

	var profile := entry.record("profile")
	base.name = profile.text("name")
	base.avatar = profile.text("avatar")
	base.frame = profile.text("frame", "")
	base.motto = profile.text("motto", "")
	base.alliance_tag = profile.text("allianceTag", "")
	return base
