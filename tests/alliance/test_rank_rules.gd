extends GutTest

const Hierarchy := preload("res://addons/4x_client/alliance/hierarchy.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RankRules := preload("res://addons/4x_client/alliance/rank_rules.gd")

const PERMISSIONS: Array[String] = ["approveRequests", "kick", "postAnnouncements", "editIdentity"]
const RANKS := [
	{"id": "low", "cap": 1},
	{"id": "middle", "permissions": ["kick"]},
	{"id": "high", "cap": 2, "permissions": ["approveRequests", "kick"]},
]
const TITLES := [
	{"id": "any", "seats": 1},
	{"id": "post", "seats": 1, "minRank": "middle"},
]

var pack: Pack
## Led by "leader". The others are called like their rank, and "lost" has one that the pack doesn't
## have any more.
var hierarchy: Hierarchy


func before_each() -> void:
	pack = _pack({"allianceRanks": RANKS, "allianceTitles": TITLES, "allianceSize": 9})
	hierarchy = Hierarchy.new()
	hierarchy.leader_id = "leader"
	for base_id: String in ["leader", "low", "middle", "high", "lost"]:
		hierarchy.rank_ids[base_id] = base_id if base_id != "leader" else ""
		hierarchy.title_ids[base_id] = ""


func test_the_pack_says_what_a_rank_may_do() -> void:
	assert_eq(_allowed("leader"), PERMISSIONS)
	assert_eq(_allowed("high"), ["approveRequests", "kick"])
	assert_eq(_allowed("middle"), ["kick"])
	for base_id: String in ["low", "lost", "nobody"]:
		assert_eq(_allowed(base_id), [], base_id)


## They stand where the lowest rank does, but don't have its permissions.
func test_a_member_without_a_rank_of_the_pack_may_do_nothing() -> void:
	pack = _pack({"allianceRanks": [{"id": "low", "permissions": ["kick"]}]})
	assert_eq(_allowed("low"), ["kick"])
	for rank_id: String in ["lost", ""]:
		hierarchy.rank_ids["lost"] = rank_id
		assert_eq(_allowed("lost"), [])


func test_without_ranks_only_the_leader_may_do_anything() -> void:
	pack = _pack({})
	hierarchy.rank_ids["low"] = ""
	assert_eq([_allowed("leader"), _allowed("low")], [PERMISSIONS, []])
	assert_eq(RankRules.missing_for_newcomer(pack, hierarchy), [])


func test_only_a_lower_rank_can_be_sent_away() -> void:
	assert_eq(_kicked_by("leader"), ["low", "middle", "high", "lost"])
	assert_eq(_kicked_by("high"), ["low", "middle", "lost"])
	assert_eq(_kicked_by("middle"), ["low", "lost"], "a lost rank is the lowest")
	assert_eq(_kicked_by("low"), [])


func test_says_first_who_may_not_send_anybody_away() -> void:
	assert_eq(_for_kicking("low", "nobody"), ["NOT_PERMITTED", "UNKNOWN_MEMBER"])
	assert_eq(_for_kicking("low", "high"), ["NOT_PERMITTED"])
	assert_eq(_for_kicking("middle", "high"), ["NOT_PERMITTED"])
	for base_id: String in ["middle", "nobody"]:
		assert_eq(_for_kicking("middle", base_id), ["UNKNOWN_MEMBER"])


func test_a_rank_has_as_many_members_as_the_pack_says() -> void:
	assert_eq(
		_described(RankRules.missing_for_rank(pack, hierarchy, "leader", "high", "low")),
		[["RANK_FULL", "low", 1, 1]]
	)
	assert_eq(_for_rank("leader", "low", "low"), [], "they have it already")
	assert_eq(_for_rank("leader", "low", "high"), [])
	assert_eq(_for_rank("leader", "low", "middle"), [], "it has no cap")
	hierarchy.rank_ids["middle"] = "high"
	assert_eq(_for_rank("leader", "low", "high"), ["RANK_FULL"])


func test_lists_everything_that_is_missing_for_a_rank() -> void:
	assert_eq(_for_rank("high", "nobody", "low"), ["NOT_PERMITTED", "UNKNOWN_MEMBER", "RANK_FULL"])
	assert_eq(_for_rank("leader", "leader", "fool"), ["UNKNOWN_MEMBER", "UNKNOWN_RANK"])


func test_says_what_is_unknown() -> void:
	assert_eq(
		_described(RankRules.missing_for_rank(pack, hierarchy, "leader", "nobody", "fool")),
		[["UNKNOWN_MEMBER", "nobody", 0, 0], ["UNKNOWN_RANK", "fool", 0, 0]]
	)
	assert_eq(
		_described(RankRules.missing_for_title(pack, hierarchy, "leader", "low", "fool")),
		[["UNKNOWN_TITLE", "fool", 0, 0]]
	)
	assert_eq(
		_described(RankRules.missing_for_kicking(pack, hierarchy, "leader", "nobody")),
		[["UNKNOWN_MEMBER", "nobody", 0, 0]]
	)


## An update can have made them fewer.
func test_more_can_have_a_seat_than_there_are() -> void:
	hierarchy.rank_ids["lost"] = "low"
	hierarchy.title_ids["high"] = "any"
	hierarchy.title_ids["low"] = "any"
	assert_eq(
		_described(RankRules.missing_for_rank(pack, hierarchy, "leader", "high", "low")),
		[["RANK_FULL", "low", 2, 1]]
	)
	assert_eq(
		_described(RankRules.missing_for_title(pack, hierarchy, "leader", "middle", "any")),
		[["TITLE_FULL", "any", 2, 1]]
	)


## They were in it before the pack had ranks.
func test_whoever_has_no_rank_counts_as_the_lowest() -> void:
	hierarchy.rank_ids["lost"] = ""
	assert_eq(_allowed("lost"), [])
	assert_true("lost" in _kicked_by("middle"))
	assert_eq(_for_title("leader", "lost", "post"), ["RANK_TOO_LOW"])
	assert_eq(_for_rank("leader", "lost", "middle"), [])


func test_a_title_needs_a_rank_and_a_seat() -> void:
	assert_eq(_for_title("leader", "low", "any"), [])
	assert_eq(_for_title("leader", "middle", "post"), [])
	assert_eq(_for_title("leader", "high", "post"), [])
	assert_eq(_for_title("leader", "lost", "post"), ["RANK_TOO_LOW"])
	hierarchy.title_ids["high"] = "post"
	assert_eq(
		_described(RankRules.missing_for_title(pack, hierarchy, "leader", "low", "post")),
		[["RANK_TOO_LOW", "middle", 0, 0], ["TITLE_FULL", "post", 1, 1]]
	)
	assert_eq(_for_title("leader", "high", "post"), [], "they have it already")


func test_a_title_can_always_be_taken_away() -> void:
	assert_eq(_for_title("leader", "low", ""), [])
	hierarchy.title_ids["low"] = "gone"
	assert_eq(_for_title("leader", "low", "gone"), [])
	assert_eq(_for_title("leader", "low", ""), [])
	assert_eq(_for_title("leader", "middle", "gone"), ["UNKNOWN_TITLE"])
	assert_eq(_for_title("high", "leader", ""), ["NOT_PERMITTED"])
	assert_eq(_for_title("leader", "nobody", "post"), ["UNKNOWN_MEMBER"])


func test_a_newcomer_needs_room_in_the_alliance_and_in_the_lowest_rank() -> void:
	assert_eq(
		_described(RankRules.missing_for_newcomer(pack, hierarchy)), [["RANK_FULL", "low", 1, 1]]
	)
	pack = _pack({"allianceRanks": RANKS, "allianceSize": 5})
	assert_eq(
		_codes(RankRules.missing_for_newcomer(pack, hierarchy)), ["ALLIANCE_FULL", "RANK_FULL"]
	)
	hierarchy.rank_ids["low"] = "middle"
	assert_eq(_codes(RankRules.missing_for_newcomer(pack, hierarchy)), ["ALLIANCE_FULL"])


func _allowed(base_id: String) -> Array:
	return PERMISSIONS.filter(
		func(permission: String) -> bool: return RankRules.can(pack, hierarchy, base_id, permission)
	)


func _kicked_by(by_id: String) -> Array:
	return hierarchy.rank_ids.keys().filter(
		func(base_id: String) -> bool: return _for_kicking(by_id, base_id).is_empty()
	)


func _for_kicking(by_id: String, base_id: String) -> Array:
	return _codes(RankRules.missing_for_kicking(pack, hierarchy, by_id, base_id))


func _for_rank(by_id: String, base_id: String, rank_id: String) -> Array:
	return _codes(RankRules.missing_for_rank(pack, hierarchy, by_id, base_id, rank_id))


func _for_title(by_id: String, base_id: String, title_id: String) -> Array:
	return _codes(RankRules.missing_for_title(pack, hierarchy, by_id, base_id, title_id))


func _pack(settings: Dictionary) -> Pack:
	return Pack.new(PackInMemory.new({"resources": [], "buildings": [], "base": settings}))


func _codes(missing: Array[FourXMissing]) -> Array:
	return missing.map(func(entry: FourXMissing) -> String: return entry.reason)


func _described(missing: Array[FourXMissing]) -> Array:
	return missing.map(
		func(entry: FourXMissing) -> Array:
			return [entry.reason, entry.id, entry.needed, entry.available]
	)
