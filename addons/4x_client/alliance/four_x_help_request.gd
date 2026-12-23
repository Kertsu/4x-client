class_name FourXHelpRequest
extends RefCounted
## A running upgrade that a member of the player's alliance wants help with, as it was when the
## server last told. It doesn't change: ask [method FourXAlliances.build_help] again for a newer
## one.

const HelpRequest := preload("four_x_help_request.gd")
const JsonRecord := preload("../shared/json_record.gd")

## The server's id of the request. The same upgrade gets another one when its owner asks again in
## another alliance.
var id: String
## The server's id of the base that is building, the same as [member FourXAllianceMember.base_id].
var base_id: String
## Whether it is the player's own.
var is_own: bool
var building_id: String
## Which of that base's buildings of this kind it is. The first one is 0.
var slot: int
## The level it has once this is done.
var level: int
## When it ends by the server's clock, in Unix milliseconds. Every help brings that forward.
## [method FourXAlliances.time_to_help] says how long still.
var ends_ms: int
## How many members have helped, up to [method FourXAlliances.most_helps].
var help_count: int
## Whether the player has.
var is_helped: bool
## What the member calls their base, and what they show of themselves, by the ids in the content
## pack. The frame is empty for a player without one. All three are empty for a moment when a member
## is new.
var name: String
var avatar: String
var frame: String


## `own_id` is the player's base. The answer doesn't have what the member shows.
static func of(entry: JsonRecord, own_id: String) -> HelpRequest:
	var request := HelpRequest.new()
	request.id = entry.text("id")
	request.base_id = entry.text("baseId")
	request.is_own = request.base_id == own_id
	request.building_id = entry.text("buildingId")
	request.slot = entry.whole_number("slot")
	request.level = entry.whole_number("targetLevel")
	request.ends_ms = entry.moment_ms("endsAt")
	request.help_count = entry.whole_number("helpCount")
	request.is_helped = entry.flag("helpedByYou")
	return request


## Whether it is about `build` of the player's own base.
func is_for(build: FourXBuild) -> bool:
	return (
		is_own and build.building_id == building_id and build.slot == slot and build.level == level
	)


## The same request with another end and what its member shows. `member` is null while the client
## doesn't know them.
func seen_with(newest_end_ms: int, member: FourXAllianceMember) -> HelpRequest:
	var seen := HelpRequest.new()
	seen.id = id
	seen.base_id = base_id
	seen.is_own = is_own
	seen.building_id = building_id
	seen.slot = slot
	seen.level = level
	seen.ends_ms = newest_end_ms
	seen.help_count = help_count
	seen.is_helped = is_helped
	if member:
		seen.name = member.name
		seen.avatar = member.avatar
		seen.frame = member.frame
	return seen
