extends RefCounted
## Who may do what in an alliance, and who can have which rank and title, as the engine decides it.
##
## `by_id` is the base of the member who gives the order, and `base_id` the one it is about.

const Hierarchy := preload("hierarchy.gd")
const JoiningRules := preload("joining_rules.gd")
const Pack := preload("../pack/pack.gd")

const APPROVE_REQUESTS := "approveRequests"
const KICK := "kick"
const POST_ANNOUNCEMENTS := "postAnnouncements"
const EDIT_IDENTITY := "editIdentity"

## The leader is above every rank.
const LEADERS_PLACE := 9_223_372_036_854_775_807


## `permission` has the engine's name. The leader can do everything. A rank that the pack doesn't
## have any more can do nothing.
static func can(pack: Pack, hierarchy: Hierarchy, base_id: String, permission: String) -> bool:
	if base_id == hierarchy.leader_id:
		return true

	var rank: FourXAllianceRank = pack.alliance.ranks.get(hierarchy.rank_ids.get(base_id, ""))
	return rank != null and permission in rank.permissions


## What keeps the alliance from taking in one more, who gets the lowest rank.
static func missing_for_newcomer(pack: Pack, hierarchy: Hierarchy) -> Array[FourXMissing]:
	var missing := JoiningRules.missing_for_approving(pack, hierarchy.rank_ids.size())
	missing.append_array(_missing_room(pack, hierarchy, pack.alliance.lowest_rank_id()))
	return missing


## Everything that keeps a member from sending another one away. The first entry has the code the
## server would refuse it with, and so it is for the two below.
static func missing_for_kicking(
	pack: Pack, hierarchy: Hierarchy, by_id: String, base_id: String
) -> Array[FourXMissing]:
	var missing: Array[FourXMissing] = []
	var is_other := _is_other_member(hierarchy, by_id, base_id)
	var is_below := _place_of(pack, hierarchy, base_id) < _place_of(pack, hierarchy, by_id)
	if not can(pack, hierarchy, by_id, KICK) or (is_other and not is_below):
		missing.append(FourXMissing.new("NOT_PERMITTED"))
	if not is_other:
		missing.append(FourXMissing.new("UNKNOWN_MEMBER", base_id))
	return missing


## The same for giving a member this rank. Nothing keeps them from the one they have.
static func missing_for_rank(
	pack: Pack, hierarchy: Hierarchy, by_id: String, base_id: String, rank_id: String
) -> Array[FourXMissing]:
	var missing := _missing_for_choosing(hierarchy, by_id, base_id)
	if rank_id not in pack.alliance.ranks:
		missing.append(FourXMissing.new("UNKNOWN_RANK", rank_id))
	elif hierarchy.rank_ids.get(base_id, "") != rank_id:
		missing.append_array(_missing_room(pack, hierarchy, rank_id))
	return missing


## The same for giving a member this title, or none for an empty one. Nothing keeps them from the
## one they have, also when the pack doesn't have it any more.
static func missing_for_title(
	pack: Pack, hierarchy: Hierarchy, by_id: String, base_id: String, title_id: String
) -> Array[FourXMissing]:
	var missing := _missing_for_choosing(hierarchy, by_id, base_id)
	if not title_id or hierarchy.title_ids.get(base_id, "") == title_id:
		return missing
	if title_id not in pack.alliance.titles:
		missing.append(FourXMissing.new("UNKNOWN_TITLE", title_id))
		return missing

	var title := pack.alliance.titles[title_id]
	if _is_other_member(hierarchy, by_id, base_id):
		if not is_high_enough(pack, hierarchy.rank_ids[base_id], title_id):
			missing.append(FourXMissing.new("RANK_TOO_LOW", title.min_rank_id))
	var holders := hierarchy.count_title(title_id)
	if holders >= title.seats:
		missing.append(FourXMissing.new("TITLE_FULL", title_id, holders, title.seats))
	return missing


## Whether a member of this rank can have the title. One that the pack doesn't have any more asks
## for no rank.
static func is_high_enough(pack: Pack, rank_id: String, title_id: String) -> bool:
	var title: FourXAllianceTitle = pack.alliance.titles.get(title_id)
	if not title or not title.min_rank_id:
		return true

	return place_of_rank(pack, rank_id) >= place_of_rank(pack, title.min_rank_id)


## 0 for the lowest rank, and for one that the pack doesn't have any more.
static func place_of_rank(pack: Pack, rank_id: String) -> int:
	return maxi(0, pack.alliance.ranks.keys().find(rank_id))


static func _place_of(pack: Pack, hierarchy: Hierarchy, base_id: String) -> int:
	if base_id == hierarchy.leader_id:
		return LEADERS_PLACE

	var rank_id: String = hierarchy.rank_ids.get(base_id, "")
	return place_of_rank(pack, rank_id)


static func _is_other_member(hierarchy: Hierarchy, by_id: String, base_id: String) -> bool:
	return hierarchy.has(base_id) and base_id != by_id


## Only the leader gives ranks and titles, and has none.
static func _missing_for_choosing(
	hierarchy: Hierarchy, by_id: String, base_id: String
) -> Array[FourXMissing]:
	var missing: Array[FourXMissing] = []
	if by_id != hierarchy.leader_id:
		missing.append(FourXMissing.new("NOT_PERMITTED"))
	if not _is_other_member(hierarchy, by_id, base_id):
		missing.append(FourXMissing.new("UNKNOWN_MEMBER", base_id))
	return missing


## `rank_id` is empty in a game without ranks, where nobody lacks room for one.
static func _missing_room(pack: Pack, hierarchy: Hierarchy, rank_id: String) -> Array[FourXMissing]:
	var rank: FourXAllianceRank = pack.alliance.ranks.get(rank_id)
	var holders := hierarchy.count_rank(rank_id)
	if rank and rank.cap != rank.NO_CAP and holders >= rank.cap:
		return [FourXMissing.new("RANK_FULL", rank_id, holders, rank.cap)]
	return []
