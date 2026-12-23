extends RefCounted
## The alliances on the fake server, by the engine's rules. There are no ranks and no requests yet.

const FakeAlliance := preload("fake_alliance.gd")
const FakeProfiles := preload("fake_profiles.gd")
const FoundingRules := preload("../alliance/founding_rules.gd")
const Pack := preload("../pack/pack.gd")
const RenameRules := preload("../rename/rename_rules.gd")

const MS_PER_SECOND := 1000

var _pack: Pack
var _profiles: FakeProfiles
var _alliances: Array[FakeAlliance] = []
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


## Null when there is none with this id.
func find(alliance_id: String) -> FakeAlliance:
	for alliance: FakeAlliance in _alliances:
		if alliance.id == alliance_id:
			return alliance
	return null


## The code that the base is refused with when it founds this alliance, or empty. `tag` is empty for
## none.
func problem(base_id: String, name: String, tag: String, now_ms: int) -> String:
	var is_member := find_of(base_id) != null
	var wait_ends_ms := FoundingRules.NO_WAIT_MS
	if base_id in _left_ms:
		wait_ends_ms = _left_ms[base_id] + _pack.alliance.wait_seconds * MS_PER_SECOND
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
	var most := _pack.alliance.most_members
	return most != _pack.alliance.NO_LIMIT and alliance.joined_ms.size() >= most


func join(alliance: FakeAlliance, base_id: String, now_ms: int) -> void:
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
	elif alliance.leader_id == base_id:
		alliance.leader_id = alliance.joined_ms.keys()[0]


## The engine's answer about a base, with the fields it has.
func to_view(base_id: String) -> Dictionary:
	var alliance := find_of(base_id)
	var view := {"alliance": null, "request": null}
	if alliance:
		view["alliance"] = alliance_to_view(alliance)
	return view


func alliance_to_view(alliance: FakeAlliance) -> Dictionary:
	return alliance.to_view(_profiles.to_view)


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
