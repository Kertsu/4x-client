extends RefCounted
## Members of an alliance who help each other to build on the fake server, by the engine's rules.

const FakeAlliances := preload("fake_alliances.gd")
const FakeBase := preload("fake_base.gd")
const FakePlayer := preload("fake_player.gd")
const HelpRules := preload("../alliance/help_rules.gd")
const IsoTime := preload("../shared/iso_time.gd")
const Pack := preload("../pack/pack.gd")
const Uuid := preload("../shared/uuid.gd")

var _pack: Pack
var _alliances: FakeAlliances
## Who plays a base: `func(base_id: String) -> FakePlayer`, or null for a base that only stands
## there.
var _find_player: Callable
## By the id of the job that builds.
var _wishes: Dictionary[String, Wish] = {}


## An upgrade that somebody wants help with.
class Wish:
	extends RefCounted
	var id: String
	var base_id: String
	## False once its owner has left the alliance in which they asked. The helps still count.
	var is_open := true
	## The bases that have helped.
	var helper_ids: Array[String] = []


func _init(pack: Pack, alliances: FakeAlliances, find_player: Callable) -> void:
	_pack = pack
	_alliances = alliances
	_find_player = find_player
	alliances.left.connect(_close)


## The code that a base is refused with when it reads who wants help, or empty.
func problem_with_reading(base_id: String) -> String:
	if not HelpRules.is_enabled(_pack):
		return "ALLIANCE_BUILD_HELP_DISABLED"
	return "" if _alliances.find_of(base_id) else "NOT_IN_ALLIANCE"


## The engine's answer about the alliance of a base.
func to_view(base_id: String, now_ms: int) -> Dictionary:
	var views: Array[Dictionary] = []
	var member_ids := _alliances.find_of(base_id).joined_ms.keys()
	member_ids.sort()
	for member_id: String in member_ids:
		var owner: FakePlayer = _find_player.call(member_id)
		if not owner:
			continue
		for build: FourXBuild in owner.base.builds:
			if build.ends_ms > now_ms and _is_open(build):
				views.append(_wish_to_view(build, base_id))

	# What ends first, and those of one moment by their base and their place in its queue.
	var listed := views.duplicate()
	views.sort_custom(
		func(left: Dictionary, right: Dictionary) -> bool:
			if left.endsAt == right.endsAt:
				return listed.find(left) < listed.find(right)
			return left.endsAt < right.endsAt
	)
	return {"requests": views, "maxHelpers": _pack.alliance.most_helps}


## Lets the base of `player` ask for help with an upgrade. Gives the code it is refused with, or an
## empty text. Then `view` gets the engine's answer.
func ask(player: FakePlayer, body: Dictionary, now_ms: int, view: Dictionary) -> String:
	var problem := problem_with_reading(player.base.id)
	if problem:
		return problem

	var building_id: String = body.buildingId
	var slot: int = body.slot
	var level: int = body.targetLevel
	var wanted := FourXBuild.new("", 0, building_id, slot, level)
	var settled := player.base.settled_to(now_ms)
	var build := HelpRules.find_running(settled.to_state(), wanted, now_ms)
	var is_asked := build != null and _is_open(build)
	var missing := HelpRules.missing_for_asking(_pack, settled.to_state(), wanted, is_asked, now_ms)
	if not missing.is_empty():
		return missing[0].reason

	player.base = settled
	var wish: Wish = _wishes.get(build.id, Wish.new())
	wish.id = Uuid.random()
	wish.base_id = player.base.id
	wish.is_open = true
	_wishes[build.id] = wish
	view.merge(_wish_to_view(build, player.base.id))
	return ""


## Lets the base `helper_id` help. Gives the code it is refused with, or an empty text. The base
## that gets help is settled first, because that is when the engine looks at what it has.
func help(helper_id: String, wish_id: String, now_ms: int) -> String:
	var problem := problem_with_reading(helper_id)
	if problem:
		return problem
	var job_id := _find_job_of(wish_id)
	if not job_id or not _alliances.are_allied(helper_id, _wishes[job_id].base_id):
		return "UNKNOWN_BUILD_HELP_REQUEST"

	var wish := _wishes[job_id]
	var owner: FakePlayer = _find_player.call(wish.base_id)
	var settled := owner.base.settled_to(now_ms)
	if not settled.builds.any(func(build: FourXBuild) -> bool: return build.id == job_id):
		return "UNKNOWN_BUILD_HELP_REQUEST"
	var missing := HelpRules.missing_for_helping(
		wish.base_id == helper_id,
		helper_id in wish.helper_ids,
		wish.helper_ids.size(),
		_pack.alliance.most_helps
	)
	if not missing.is_empty():
		return missing[0].reason

	wish.helper_ids.append(helper_id)
	settled.speed_up(job_id, _pack.alliance.seconds_per_help + _bonus_of(settled))
	owner.base = settled
	return ""


## What the buildings, researches and perks of a base add to every help that it gets.
func _bonus_of(base: FakeBase) -> int:
	var seconds := 0
	for building_id: String in _pack.buildings:
		var levels: PackedInt32Array = base.levels.get(building_id, PackedInt32Array())
		for number: int in levels:
			var level := _pack.buildings[building_id].find_level(number)
			seconds += level.gives.build_help_bonus_seconds if level else 0
	for research_id: String in _pack.research:
		var number: int = base.research.get(research_id, 0)
		var level := _pack.research[research_id].find_level(number)
		seconds += level.gives.build_help_bonus_seconds if level else 0
	for perk: FourXPerk in base.perks:
		var item: FourXItem = _pack.items.get(perk.item_id)
		seconds += item.build_help_bonus_seconds if item else 0
	return seconds


func _is_open(build: FourXBuild) -> bool:
	return build.id in _wishes and _wishes[build.id].is_open


## The job that an open wish is about, or empty.
func _find_job_of(wish_id: String) -> String:
	for job_id: String in _wishes:
		if _wishes[job_id].id == wish_id and _wishes[job_id].is_open:
			return job_id
	return ""


## Nobody can help a base any more that has left its alliance.
func _close(base_id: String) -> void:
	for wish: Wish in _wishes.values():
		if wish.base_id == base_id:
			wish.is_open = false


func _wish_to_view(build: FourXBuild, viewer_id: String) -> Dictionary:
	var wish := _wishes[build.id]
	return {
		"id": wish.id,
		"baseId": wish.base_id,
		"buildingId": build.building_id,
		"slot": build.slot,
		"targetLevel": build.level,
		"endsAt": IsoTime.from_unix_ms(build.ends_ms),
		"helpCount": wish.helper_ids.size(),
		"helpedByYou": viewer_id in wish.helper_ids,
	}
