extends RefCounted
## Who leads an alliance, and the rank and the title of everybody in it.

const Hierarchy := preload("hierarchy.gd")

var leader_id: String
## Of every member, by the id of their base. Empty for the leader, in a game without ranks, and for
## a member from before the game had them.
var rank_ids: Dictionary[String, String] = {}
## The same, and empty for a member without a title.
var title_ids: Dictionary[String, String] = {}


static func of(alliance: FourXAlliance) -> Hierarchy:
	var hierarchy := Hierarchy.new()
	hierarchy.leader_id = alliance.leader_id
	for member: FourXAllianceMember in alliance.members:
		hierarchy.rank_ids[member.base_id] = member.rank_id
		hierarchy.title_ids[member.base_id] = member.title_id
	return hierarchy


func has(base_id: String) -> bool:
	return base_id in rank_ids


## How many members have this rank.
func count_rank(rank_id: String) -> int:
	return rank_ids.values().count(rank_id)


## How many members have this title.
func count_title(title_id: String) -> int:
	return title_ids.values().count(title_id)
