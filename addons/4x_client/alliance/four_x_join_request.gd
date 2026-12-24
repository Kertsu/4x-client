class_name FourXJoinRequest
extends RefCounted
## Somebody who asks to join the player's alliance, as it was when the server last told. It doesn't
## change: ask [method FourXAlliances.requests] again for a newer one.

const JoinRequest := preload("four_x_join_request.gd")
const JsonRecord := preload("../shared/json_record.gd")
const ShownProfile := preload("../profile/shown_profile.gd")

## The server's id of their base, for [method FourXAlliances.approve] and
## [method FourXAlliances.reject]. It is the same as [member FourXMapBase.id].
var base_id: String
## Since when they ask, by the server's clock in Unix milliseconds.
var asked_ms: int
## What they call their base. The server tells it a moment after the request, one by one. Until then
## this and all below are empty.
var name: String
## What they show of themselves, by the ids in the content pack. The frame is empty for a player
## without one.
var avatar: String
var frame: String
## A few words the player wrote. Empty without them, and in a game that has none.
var motto: String


static func of(entry: JsonRecord) -> JoinRequest:
	var request := JoinRequest.new()
	request.base_id = entry.text("baseId")
	request.asked_ms = entry.moment_ms("requestedAt")
	return request


## The same request with what its player shows. `profile` is null while that isn't known.
func seen_with(profile: ShownProfile) -> JoinRequest:
	var seen := JoinRequest.new()
	seen.base_id = base_id
	seen.asked_ms = asked_ms
	if profile:
		seen.name = profile.name
		seen.avatar = profile.avatar
		seen.frame = profile.frame
		seen.motto = profile.motto
	return seen
