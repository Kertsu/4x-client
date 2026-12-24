extends RefCounted
## One alliance on the fake server.

const FakeFeed := preload("fake_feed.gd")
const Hierarchy := preload("../alliance/hierarchy.gd")
const IdentityRules := preload("../alliance/identity_rules.gd")
const IsoTime := preload("../shared/iso_time.gd")
const Uuid := preload("../shared/uuid.gd")

var id := Uuid.random()
var name: String
## Empty for none.
var tag: String
var description := ""
var leader_id: String:
	get:
		return hierarchy.leader_id
	set(base_id):
		hierarchy.leader_id = base_id
## Who leads it, and everybody's rank and title.
var hierarchy := Hierarchy.new()
var founded_ms: int
## When its name or tag changed last.
var changed_ms := IdentityRules.NEVER_MS
## When each member came in, by the id of their base. Whoever has been in longest comes first.
var joined_ms: Dictionary[String, int] = {}
## What was written to all members. It is gone with the alliance.
var feed := FakeFeed.new()


func set_seat(base_id: String, rank_id: String, title_id: String = "") -> void:
	hierarchy.rank_ids[base_id] = rank_id
	hierarchy.title_ids[base_id] = title_id


func remove(base_id: String) -> void:
	joined_ms.erase(base_id)
	hierarchy.rank_ids.erase(base_id)
	hierarchy.title_ids.erase(base_id)


## With the fields of the engine's answer. `profile_of` gives the profile of a base:
## `func(base_id: String) -> Dictionary`.
func to_view(profile_of: Callable) -> Dictionary:
	var members: Array[Dictionary] = []
	for base_id: String in joined_ms:
		(
			members
			. append(
				{
					"baseId": base_id,
					"joinedAt": IsoTime.from_unix_ms(joined_ms[base_id]),
					"rankId": _or_null(hierarchy.rank_ids[base_id]),
					"titleId": _or_null(hierarchy.title_ids[base_id]),
					"profile": profile_of.call(base_id),
				}
			)
		)

	return {
		"id": id,
		"name": name,
		"tag": _or_null(tag),
		"description": description,
		"leaderBaseId": leader_id,
		"members": members,
		"createdAt": IsoTime.from_unix_ms(founded_ms),
	}


## The engine has null for what isn't there.
func _or_null(text: String) -> Variant:
	if text:
		return text
	return null
