extends RefCounted
## The alliances on the fake server, by the engine's rules. There are no ranks yet.

const FakeAlliance := preload("fake_alliance.gd")
const FakeJoinRequests := preload("fake_join_requests.gd")
const FakeProfiles := preload("fake_profiles.gd")
const FoundingRules := preload("../alliance/founding_rules.gd")
const JoiningRules := preload("../alliance/joining_rules.gd")
const LeadingRules := preload("../alliance/leading_rules.gd")
const Pack := preload("../pack/pack.gd")
const RenameRules := preload("../rename/rename_rules.gd")

const MS_PER_SECOND := 1000

var _pack: Pack
var _profiles: FakeProfiles
var _alliances: Array[FakeAlliance] = []
var _requests := FakeJoinRequests.new()
## When each base left an alliance last, by its id.
var _left_ms: Dictionary[String, int] = {}


func _init(pack: Pack, profiles: FakeProfiles) -> void:
	_pack = pack
	_profiles = profiles


## Null for a base in none.
func find_of(base_id: String) -> FakeAlliance:
	for alliance: FakeAlliance in _alliances:
		if base_id in alliance.joined_ms:
			return alliance
	return null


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
	join(alliance, base_id, now_ms)
	return alliance


func is_full(alliance: FakeAlliance) -> bool:
	return not JoiningRules.missing_for_approving(_pack, alliance.joined_ms.size()).is_empty()


## The code that the base is refused with when it asks to join, or empty. There is one world here,
## so nobody asks in the wrong one.
func problem_with_asking(base_id: String, alliance_id: String, now_ms: int) -> String:
	if not FakeJoinRequests.is_id(alliance_id):
		return "BAD_REQUEST"
	if not find(alliance_id):
		return "UNKNOWN_ALLIANCE"
	var missing := JoiningRules.missing(find_of(base_id) != null, _wait_ends_ms(base_id), now_ms)
	return missing[0].reason if not missing.is_empty() else ""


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
	if alliance.leader_id != base_id:
		return "NOT_PERMITTED"
	if not _requests.has(asking_id.to_lower(), alliance.id):
		return "UNKNOWN_REQUEST"
	return "ALLIANCE_FULL" if is_approved and is_full(alliance) else ""


## Lets `asking_id` in, or turns them away. Gives the engine's answer.
func decide(base_id: String, asking_id: String, is_approved: bool, now_ms: int) -> Dictionary:
	var alliance := find_of(base_id)
	if is_approved:
		join(alliance, asking_id.to_lower(), now_ms)
		return alliance_to_view(alliance)

	_requests.remove(asking_id.to_lower())
	return requests_to_view(alliance)


func requests_to_view(alliance: FakeAlliance) -> Dictionary:
	return _requests.list_to_view(alliance.id)


func join(alliance: FakeAlliance, base_id: String, now_ms: int) -> void:
	_requests.remove(base_id)
	alliance.joined_ms[base_id] = now_ms
	_profiles.set_alliance(base_id, alliance)


## Takes a base out of its alliance. The one who has been in longest leads it after its leader, and
## without anybody it is gone.
func leave(base_id: String, now_ms: int) -> void:
	var alliance := find_of(base_id)
	alliance.joined_ms.erase(base_id)
	_left_ms[base_id] = now_ms
	_profiles.set_alliance(base_id, null)

	if alliance.joined_ms.is_empty():
		_alliances.erase(alliance)
		_requests.remove_all_to(alliance.id)
	elif alliance.leader_id == base_id:
		alliance.leader_id = alliance.joined_ms.keys()[0]


## The code that the base is refused with when it describes its alliance like this, or empty.
func problem_with_describing(base_id: String, description: String) -> String:
	var alliance := find_of(base_id)
	if not alliance:
		return "NOT_IN_ALLIANCE"
	var is_leader := alliance.leader_id == base_id
	var missing := LeadingRules.missing_for_describing(is_leader, description)
	return missing[0].reason if not missing.is_empty() else ""


## The same when it ends its alliance.
func problem_with_ending(base_id: String) -> String:
	var alliance := find_of(base_id)
	if not alliance:
		return "NOT_IN_ALLIANCE"
	return "" if alliance.leader_id == base_id else "NOT_PERMITTED"


## The same when it sends `member_id` away or makes them the leader. Here capital letters do make a
## difference in an id, like on the engine.
func problem_with_member(base_id: String, member_id: String) -> String:
	if not FakeJoinRequests.is_id(member_id):
		return "BAD_REQUEST"
	var refusal := problem_with_ending(base_id)
	if refusal:
		return refusal
	var is_other := member_id in find_of(base_id).joined_ms and member_id != base_id
	return "" if is_other else "UNKNOWN_MEMBER"


## Takes everybody out of an alliance, so that it is gone.
func end(alliance: FakeAlliance, now_ms: int) -> void:
	for base_id: String in alliance.joined_ms.keys():
		leave(base_id, now_ms)


## The engine's answer about a base, with the fields it has.
func to_view(base_id: String) -> Dictionary:
	var alliance := find_of(base_id)
	var view := {"alliance": null, "request": _requests.to_view(base_id)}
	if alliance:
		view["alliance"] = alliance_to_view(alliance)
	return view


func alliance_to_view(alliance: FakeAlliance) -> Dictionary:
	return alliance.to_view(_profiles.to_view)


func _wait_ends_ms(base_id: String) -> int:
	if base_id not in _left_ms:
		return FoundingRules.NO_WAIT_MS
	return _left_ms[base_id] + _pack.alliance.wait_seconds * MS_PER_SECOND


## In the engine's order: what is wrong with a text, whether it is banned, and at the end whether
## somebody has it.
func _first_problem(missing: Array[FourXMissing], name: String, tag: String) -> String:
	var first := missing[0].reason if not missing.is_empty() else ""
	if first and first != "INVALID_TAG":
		return first
	if _profiles.is_banned(RenameRules.trimmed(name)):
		return "NAME_NOT_ALLOWED"
	if first:
		return first
	if tag and _profiles.is_banned(tag):
		return "TAG_NOT_ALLOWED"
	return _problem_with_others(name, tag)


## There is one world here.
func _problem_with_others(name: String, tag: String) -> String:
	var key_of := _profiles.key_of
	if _alliances.any(
		func(other: FakeAlliance) -> bool: return key_of.call(other.name) == key_of.call(name)
	):
		return "NAME_TAKEN"
	if (
		tag
		and _alliances.any(
			func(other: FakeAlliance) -> bool: return key_of.call(other.tag) == key_of.call(tag)
		)
	):
		return "TAG_TAKEN"
	return ""
