extends RefCounted
## The alliances on the fake server, by the engine's rules.

## A base has left its alliance, in whatever way.
signal left(base_id: String)
## A base has joined an alliance, in whatever way but by founding it.
signal joined(alliance: FakeAlliance, base_id: String, now_ms: int)
## News for those of these bases that listen, see `fake_live.gd`.
signal told(base_ids: Array, message: Dictionary)

const AnnouncingRules := preload("../alliance/announcing_rules.gd")
const FakeAlliance := preload("fake_alliance.gd")
const FakeBase := preload("fake_base.gd")
const FakeFeed := preload("fake_feed.gd")
const FakeJoinRequests := preload("fake_join_requests.gd")
const FakeProfiles := preload("fake_profiles.gd")
const FakeStints := preload("fake_stints.gd")
const FoundingRules := preload("../alliance/founding_rules.gd")
const IdentityRules := preload("../alliance/identity_rules.gd")
const JoiningRules := preload("../alliance/joining_rules.gd")
const LeadingRules := preload("../alliance/leading_rules.gd")
const Pack := preload("../pack/pack.gd")
const RankRules := preload("../alliance/rank_rules.gd")
const RenameRules := preload("../rename/rename_rules.gd")

const MS_PER_SECOND := 1000

## What the engine only looks at after it has looked for banned words in the name.
const AFTER_BANNED_NAME: Array[String] = [
	"INVALID_TAG", "IDENTITY_COOLDOWN", "INSUFFICIENT_RESOURCES", "INSUFFICIENT_ITEMS"
]

var _pack: Pack
var _profiles: FakeProfiles
var _alliances: Array[FakeAlliance] = []
var _requests := FakeJoinRequests.new()
## When each base left an alliance last, by its id.
var _left_ms: Dictionary[String, int] = {}
## Since when everybody has their rank and title. Every change of one goes through `follow`.
var _stints: FakeStints


func _init(pack: Pack, profiles: FakeProfiles) -> void:
	_pack = pack
	_profiles = profiles
	_stints = FakeStints.new(pack)


## Null for a base in none.
func find_of(base_id: String) -> FakeAlliance:
	for alliance: FakeAlliance in _alliances:
		if base_id in alliance.joined_ms:
			return alliance
	return null


## Whether two bases are on one side now. A base is always on its own.
func are_allied(base_id: String, other_id: String) -> bool:
	return (
		base_id == other_id or (find_of(base_id) != null and find_of(base_id) == find_of(other_id))
	)


## Null when there is none with this id. Capital letters make no difference.
func find(alliance_id: String) -> FakeAlliance:
	for alliance: FakeAlliance in _alliances:
		if alliance.id == alliance_id.to_lower():
			return alliance
	return null


## The code that the base is refused with when it founds this alliance, or empty. `tag` is empty for
## none.
func problem(base_id: String, name: String, tag: String, now_ms: int) -> String:
	var is_member := find_of(base_id) != null
	var wait_ends_ms := _wait_ends_ms(base_id)
	return _first_problem(
		FoundingRules.missing(_pack, is_member, wait_ends_ms, name, tag, now_ms), name, tag
	)


## The same for an alliance that is put there, whoever founds it.
func problem_with(name: String, tag: String) -> String:
	return _first_problem(
		FoundingRules.missing(_pack, false, FoundingRules.NO_WAIT_MS, name, tag, 0), name, tag
	)


func found(base_id: String, name: String, tag: String, now_ms: int) -> FakeAlliance:
	var alliance := FakeAlliance.new()
	alliance.name = RenameRules.trimmed(name)
	alliance.tag = tag
	alliance.leader_id = base_id
	alliance.founded_ms = now_ms
	_alliances.append(alliance)
	_add_member(alliance, base_id, now_ms)
	return alliance


## The code that somebody new is refused with, or empty.
func problem_with_newcomer(alliance: FakeAlliance) -> String:
	return _code_of(RankRules.missing_for_newcomer(_pack, alliance.hierarchy))


## The code that the base is refused with when it asks to join, or empty. There is one world here,
## so nobody asks in the wrong one.
func problem_with_asking(base_id: String, alliance_id: String, now_ms: int) -> String:
	if not FakeJoinRequests.is_id(alliance_id):
		return "BAD_REQUEST"
	if not find(alliance_id):
		return "UNKNOWN_ALLIANCE"
	var missing := JoiningRules.missing(find_of(base_id) != null, _wait_ends_ms(base_id), now_ms)
	return _code_of(missing)


## Gives the engine's answer.
func ask(base_id: String, alliance_id: String, now_ms: int) -> Dictionary:
	_requests.add(base_id, find(alliance_id).id, now_ms)
	return _requests.to_view(base_id)


## Whether there was a request to take back.
func take_back(base_id: String) -> bool:
	return _requests.remove(base_id)


## The code that the base is refused with when it lets `asking_id` in or turns them away, or empty.
func problem_with_deciding(base_id: String, asking_id: String, is_approved: bool) -> String:
	if not FakeJoinRequests.is_id(asking_id):
		return "BAD_REQUEST"
	var alliance := find_of(base_id)
	if not alliance:
		return "NOT_IN_ALLIANCE"
	if not RankRules.can(_pack, alliance.hierarchy, base_id, RankRules.APPROVE_REQUESTS):
		return "NOT_PERMITTED"
	if not _requests.has(asking_id, alliance.id):
		return "UNKNOWN_REQUEST"
	return problem_with_newcomer(alliance) if is_approved else ""


## Lets `asking_id` in, or turns them away. Gives the engine's answer.
func decide(base_id: String, asking_id: String, is_approved: bool, now_ms: int) -> Dictionary:
	var alliance := find_of(base_id)
	if is_approved:
		join(alliance, asking_id, now_ms)
		return alliance_to_view(alliance)

	_requests.remove(asking_id)
	return requests_to_view(alliance)


func requests_to_view(alliance: FakeAlliance) -> Dictionary:
	return _requests.list_to_view(alliance.id)


func join(alliance: FakeAlliance, base_id: String, now_ms: int) -> void:
	_add_member(alliance, base_id, now_ms)
	joined.emit(alliance, base_id, now_ms)


## Puts a base into an alliance without asking, or out of theirs for an empty `alliance_id`. Gives
## what is wrong, or an empty text.
func put(base_id: String, alliance_id: String, now_ms: int) -> String:
	if not _profiles.has(base_id):
		return "The fake server has no base %s." % base_id
	var alliance := find(alliance_id)
	if alliance_id and not alliance:
		return "The fake server has no alliance %s." % alliance_id
	var before := find_of(base_id)
	if before == alliance:
		return ""
	var refusal := problem_with_newcomer(alliance) if alliance else ""
	if refusal:
		var place := "alliance" if refusal == "ALLIANCE_FULL" else "lowest rank of the alliance"
		return "The %s %s is full." % [place, alliance.name]

	if before:
		leave(base_id, now_ms)
	if alliance:
		join(alliance, base_id, now_ms)
	return ""


## Takes a base out of its alliance. After its leader, the member with the highest rank leads it,
## and of several the one who has been in longest. Without anybody it is gone. With
## `do_all_go`, nobody is told who left.
func leave(base_id: String, now_ms: int, do_all_go: bool = false) -> void:
	var alliance := find_of(base_id)
	alliance.remove(base_id)
	_left_ms[base_id] = now_ms
	_profiles.set_alliance(base_id, null)

	if alliance.joined_ms.is_empty():
		_alliances.erase(alliance)
		_requests.remove_all_to(alliance.id)
	elif alliance.leader_id == base_id:
		alliance.leader_id = _next_leader_of(alliance)
		alliance.set_seat(alliance.leader_id, "")
	_stints.follow(alliance, now_ms)
	left.emit(base_id)
	told.emit([base_id], {"type": "alliance", "alliance": null})
	if not do_all_go:
		_tell_members(alliance, "member.left")


## The code that the base is refused with when it describes its alliance like this, or empty.
func problem_with_describing(base_id: String, description: String) -> String:
	var alliance := find_of(base_id)
	if not alliance:
		return "NOT_IN_ALLIANCE"
	var is_leader := alliance.leader_id == base_id
	return _code_of(LeadingRules.missing_for_describing(is_leader, description))


## The same when it changes the name or the tag of its alliance. `new` has only what is another one,
## by the engine's names.
func problem_with_identity(base: FakeBase, new: Dictionary[String, String], now_ms: int) -> String:
	var alliance := find_of(base.id)
	var is_permitted := RankRules.can(_pack, alliance.hierarchy, base.id, RankRules.EDIT_IDENTITY)
	var missing := IdentityRules.missing(
		_pack, base.to_state(), is_permitted, new, alliance.changed_ms, now_ms
	)
	# The engine doesn't look at what stays.
	var name: String = new.get(IdentityRules.NAME, "")
	var tag: String = new.get(IdentityRules.TAG, "")
	return _first_problem(missing, name, tag, alliance)


## Gives the alliance what `new` has.
func set_identity(alliance: FakeAlliance, new: Dictionary[String, String], now_ms: int) -> void:
	var name: String = new.get(IdentityRules.NAME, alliance.name)
	alliance.name = RenameRules.trimmed(name)
	alliance.tag = new.get(IdentityRules.TAG, alliance.tag)
	if IdentityRules.is_remembered(_pack):
		alliance.changed_ms = now_ms


## The same when it ends its alliance.
func problem_with_ending(base_id: String) -> String:
	var alliance := find_of(base_id)
	if not alliance:
		return "NOT_IN_ALLIANCE"
	return "" if alliance.leader_id == base_id else "NOT_PERMITTED"


## The same when it makes `member_id` the leader.
func problem_with_heir(base_id: String, member_id: String) -> String:
	var refusal := _problem_with_ids(base_id, member_id)
	if not refusal:
		refusal = problem_with_ending(base_id)
	if refusal:
		return refusal
	var is_other := member_id in find_of(base_id).joined_ms and member_id != base_id
	return "" if is_other else "UNKNOWN_MEMBER"


## The same when it sends `member_id` away.
func problem_with_kicking(base_id: String, member_id: String) -> String:
	var refusal := _problem_with_ids(base_id, member_id)
	if refusal:
		return refusal
	var hierarchy := find_of(base_id).hierarchy
	return _code_of(RankRules.missing_for_kicking(_pack, hierarchy, base_id, member_id))


## The same when it gives `member_id` a rank.
func problem_with_rank(base_id: String, member_id: String, rank_id: String) -> String:
	var refusal := _problem_with_ids(base_id, member_id)
	if refusal:
		return refusal
	var hierarchy := find_of(base_id).hierarchy
	return _code_of(RankRules.missing_for_rank(_pack, hierarchy, base_id, member_id, rank_id))


## The same when it gives `member_id` a title, or takes it away for an empty one.
func problem_with_title(base_id: String, member_id: String, title_id: String) -> String:
	var refusal := _problem_with_ids(base_id, member_id)
	if refusal:
		return refusal
	var hierarchy := find_of(base_id).hierarchy
	return _code_of(RankRules.missing_for_title(_pack, hierarchy, base_id, member_id, title_id))


## A title that needs a higher rank is lost.
func set_rank(member_id: String, rank_id: String, now_ms: int) -> void:
	var alliance := find_of(member_id)
	var title_id := alliance.hierarchy.title_ids[member_id]
	var keeps_title := RankRules.is_high_enough(_pack, rank_id, title_id)
	alliance.set_seat(member_id, rank_id, title_id if keeps_title else "")
	_stints.follow(alliance, now_ms)


func set_title(member_id: String, title_id: String, now_ms: int) -> void:
	var alliance := find_of(member_id)
	alliance.hierarchy.title_ids[member_id] = title_id
	_stints.follow(alliance, now_ms)


## Gives a member this rank and this title without its leader's word. Gives the code that the server
## would refuse the leader with, and changes nothing then, or an empty text. No leader can take a
## rank away, but on the engine a member from before the pack had ranks is without one.
func put_at_rank(base_id: String, rank_id: String, title_id: String, now_ms: int) -> String:
	var alliance := find_of(base_id)
	if not alliance:
		return "NOT_IN_ALLIANCE"

	var rank_before := alliance.hierarchy.rank_ids[base_id]
	var title_before := alliance.hierarchy.title_ids[base_id]
	var refusal := ""
	if rank_id and rank_id != rank_before:
		refusal = problem_with_rank(alliance.leader_id, base_id, rank_id)
	if refusal:
		return refusal

	# The title goes by the new rank, also one that they have.
	alliance.set_seat(base_id, rank_id)
	refusal = problem_with_title(alliance.leader_id, base_id, title_id)
	if refusal:
		alliance.set_seat(base_id, rank_before, title_before)
		return refusal

	alliance.set_seat(base_id, rank_id, title_id)
	_stints.follow(alliance, now_ms)
	return ""


## The code that the base is refused with when it writes this to its alliance, or empty.
func problem_with_announcing(base_id: String, text: String, now_ms: int) -> String:
	var alliance := find_of(base_id)
	if not alliance:
		return "NOT_IN_ALLIANCE"
	var hierarchy := alliance.hierarchy
	var is_permitted := RankRules.can(_pack, hierarchy, base_id, RankRules.POST_ANNOUNCEMENTS)
	return _code_of(AnnouncingRules.missing(is_permitted, text, alliance.feed.newest_ms(), now_ms))


## Gives the engine's answer.
func announce(base_id: String, text: String, now_ms: int) -> Dictionary:
	var alliance := find_of(base_id)
	alliance.feed.add(base_id, text, now_ms)
	_tell_members(alliance, "announcement.posted")
	return alliance.feed.newest_to_view(alliance.id)


## Lets any member write, also one whose rank doesn't. Gives the code that the server would refuse
## another one with, or an empty text.
func put_announcement(base_id: String, text: String, now_ms: int) -> String:
	var alliance := find_of(base_id)
	if not alliance:
		return "NOT_IN_ALLIANCE"
	var missing := AnnouncingRules.missing(true, text, alliance.feed.newest_ms(), now_ms)
	if missing.is_empty():
		alliance.feed.add(base_id, text, now_ms)
		_tell_members(alliance, "announcement.posted")
	return _code_of(missing)


## The code that the base is refused with when it reads what was written to its alliance, or empty.
## `cursor` is where the page begins, or empty for the first one.
func problem_with_reading(base_id: String, cursor: String) -> String:
	if cursor and not FakeFeed.find_end(cursor):
		return "BAD_REQUEST"
	return "" if find_of(base_id) else "NOT_IN_ALLIANCE"


func announcements_to_view(base_id: String, cursor: String) -> Dictionary:
	var alliance := find_of(base_id)
	return alliance.feed.page_to_view(alliance.id, FakeFeed.find_end(cursor))


## The engine's answer about what a base can claim for its ranks and titles, in an alliance or not.
func rewards_to_view(base_id: String, now_ms: int) -> Dictionary:
	return _stints.to_view(base_id, now_ms)


## Takes all of that from what waits. Null when there is nothing.
func take_rewards(base_id: String, now_ms: int) -> FourXReward:
	return _stints.take_all(base_id, now_ms)


## The new leader has no rank and no title. The old one gets that rank, without a title.
func hand_over(alliance: FakeAlliance, member_id: String, now_ms: int) -> void:
	alliance.set_seat(alliance.leader_id, alliance.hierarchy.rank_ids[member_id])
	alliance.set_seat(member_id, "")
	alliance.leader_id = member_id
	_stints.follow(alliance, now_ms)


## Takes everybody out of an alliance, so that it is gone.
func end(alliance: FakeAlliance, now_ms: int) -> void:
	for base_id: String in alliance.joined_ms.keys():
		leave(base_id, now_ms, true)


## The engine's answer about a base, with the fields it has.
func to_view(base_id: String) -> Dictionary:
	var alliance := find_of(base_id)
	var view := {"alliance": null, "request": _requests.to_view(base_id)}
	if alliance:
		view["alliance"] = alliance_to_view(alliance)
	return view


func alliance_to_view(alliance: FakeAlliance) -> Dictionary:
	return alliance.to_view(_profiles.to_view)


## Everybody but its founder gets the lowest rank.
func _add_member(alliance: FakeAlliance, base_id: String, now_ms: int) -> void:
	_requests.remove(base_id)
	alliance.joined_ms[base_id] = now_ms
	var is_leader := base_id == alliance.leader_id
	alliance.set_seat(base_id, "" if is_leader else _pack.alliance.lowest_rank_id())
	_stints.follow(alliance, now_ms)
	_profiles.set_alliance(base_id, alliance)
	_tell_members(alliance, "member.joined", base_id)
	told.emit([base_id], {"type": "alliance", "alliance": {"id": alliance.id}})


## `newcomer_id` is somebody who learns it from the alliance itself.
func _tell_members(alliance: FakeAlliance, news: String, newcomer_id: String = "") -> void:
	var base_ids := alliance.joined_ms.keys()
	base_ids.erase(newcomer_id)
	told.emit(base_ids, {"topic": "alliance:%s" % alliance.id, "type": news})


## What is wrong with an order about another member, before anybody looks at who they are.
func _problem_with_ids(base_id: String, member_id: String) -> String:
	if not FakeJoinRequests.is_id(member_id):
		return "BAD_REQUEST"
	return "" if find_of(base_id) else "NOT_IN_ALLIANCE"


## Its members are in the order in which they came.
func _next_leader_of(alliance: FakeAlliance) -> String:
	var next := ""
	var highest := -1
	for base_id: String in alliance.joined_ms:
		var place := RankRules.place_of_rank(_pack, alliance.hierarchy.rank_ids[base_id])
		if place > highest:
			next = base_id
			highest = place
	return next


func _code_of(missing: Array[FourXMissing]) -> String:
	return missing[0].reason if not missing.is_empty() else ""


func _wait_ends_ms(base_id: String) -> int:
	if base_id not in _left_ms:
		return FoundingRules.NO_WAIT_MS
	return _left_ms[base_id] + _pack.alliance.wait_seconds * MS_PER_SECOND


## In the engine's order: what is wrong with a text, whether it is banned, whether it is too soon,
## whether somebody else has it, and at the end the price. A text that isn't given is empty. `own`
## is the alliance that is changed, or null for a new one.
func _first_problem(
	missing: Array[FourXMissing], name: String, tag: String, own: FakeAlliance = null
) -> String:
	var first := _code_of(missing)
	if first and first not in AFTER_BANNED_NAME:
		return first
	if name and _profiles.is_banned(RenameRules.trimmed(name)):
		return "NAME_NOT_ALLOWED"
	if first == "INVALID_TAG":
		return first
	if tag and _profiles.is_banned(tag):
		return "TAG_NOT_ALLOWED"
	if first == "IDENTITY_COOLDOWN":
		return first
	var taken := _problem_with_others(name, tag, own)
	return taken if taken else first


## There is one world here.
func _problem_with_others(name: String, tag: String, own: FakeAlliance) -> String:
	var others := _alliances.filter(func(other: FakeAlliance) -> bool: return other != own)
	var key_of := _profiles.key_of
	if others.any(
		func(other: FakeAlliance) -> bool: return key_of.call(other.name) == key_of.call(name)
	):
		return "NAME_TAKEN"
	if (
		tag
		and others.any(
			func(other: FakeAlliance) -> bool: return key_of.call(other.tag) == key_of.call(tag)
		)
	):
		return "TAG_TAKEN"
	return ""
