class_name FourXRankingEntry
extends RefCounted
## A player's place in the ranking of an event, as it was when the server last told. It doesn't
## change: ask [method FourXEvents.ranking] again for what is there now.

const JsonRecord := preload("../shared/json_record.gd")
const ShownProfile := preload("../profile/shown_profile.gd")

## Their place, from 1 on. The server gives no two players the same. But it tells 50 places at a
## time, and somebody can score or lose points in between. Then a number is missing after those 50,
## or there twice, until the list is read again.
var rank: int
## What they have scored, as far as the server has saved it.
var points: int
## The server's id of their base, the same as [member FourXMapBase.id].
var base_id: String
## Whether it is the player.
var is_own: bool
## What they call their base now. The server tells it a moment after the place. Until then this and
## the three below are empty.
var name: String
## What they show of themselves, by the ids in the content pack. The frame is empty for a player
## without one.
var avatar: String
var frame: String
## The tag of their alliance. Empty for a player in none, or in one without a tag.
var alliance_tag: String


## Without what the player shows, which the answer doesn't have.
static func of(entry: JsonRecord) -> FourXRankingEntry:
	var place := FourXRankingEntry.new()
	place.rank = entry.whole_number("rank")
	place.points = entry.whole_number("points")
	place.base_id = entry.text("id")
	return place


## The same place for the player with the base `own_id`. `profile` is null while it isn't known.
func seen_by(own_id: String, profile: ShownProfile) -> FourXRankingEntry:
	var seen := FourXRankingEntry.new()
	seen.rank = rank
	seen.points = points
	seen.base_id = base_id
	seen.is_own = base_id == own_id
	if profile:
		seen.name = profile.name
		seen.avatar = profile.avatar
		seen.frame = profile.frame
		seen.alliance_tag = profile.alliance_tag
	return seen
