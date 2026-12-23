extends RefCounted
## What players order about alliances on the fake server. It reads the requests, keeps the engine's
## answers and refuses, and the rules are in `fake_alliances.gd`.

const Answer := preload("../connection/answer.gd")
const FakeAlliances := preload("fake_alliances.gd")
const FakePlayer := preload("fake_player.gd")
const Request := preload("../connection/request.gd")

const BAD_REQUEST := 400
const NOT_FOUND := 404
const CONFLICT := 409
const TOO_MANY_REQUESTS := 429

var _alliances: FakeAlliances
## By method and path under the base. An order that runs keeps its answer for its key. Otherwise it
## gives the code it is refused with:
## `func(player: FakePlayer, request: Request, now_ms: int) -> String`.
var _orders: Dictionary[String, Callable] = {
	"POST alliance": _found,
	"POST alliance/leave": _leave,
	"POST alliance/request": _ask,
	"DELETE alliance/request": _take_back,
	"POST alliance/approve": _decide.bind(true),
	"POST alliance/reject": _decide.bind(false),
	"PUT alliance/description": _describe,
	"POST alliance/kick": _kick,
	"POST alliance/leader": _hand_over,
	"POST alliance/rank": _set_rank,
	"POST alliance/title": _set_title,
	"POST alliance/disband": _disband,
	"POST alliance/announcements": _announce,
	"POST alliance/rewards/claim": _claim,
}


func _init(alliances: FakeAlliances) -> void:
	_alliances = alliances


## Whether `request` is one of these orders. `steps` is its path under the base.
func has(request: Request, steps: PackedStringArray) -> bool:
	return _name_of(request, steps) in _orders


## Null when it has run, with the engine's answer in the results of `player`.
func take(player: FakePlayer, request: Request, steps: PackedStringArray, now_ms: int) -> Answer:
	var problem: String = _orders[_name_of(request, steps)].call(player, request, now_ms)
	return refuse(problem) if problem else null


## Says no with the code `problem`.
static func refuse(problem: String) -> Answer:
	var status := BAD_REQUEST
	if problem in ["UNKNOWN_ALLIANCE", "UNKNOWN_REQUEST"]:
		status = NOT_FOUND
	elif (
		problem
		in [
			"ALREADY_IN_ALLIANCE",
			"NOT_IN_ALLIANCE",
			"ALLIANCE_COOLDOWN",
			"ALLIANCE_FULL",
			"RANK_FULL",
			"TITLE_FULL",
			"RANK_TOO_LOW",
			"NOT_PERMITTED",
			"NAME_TAKEN",
			"TAG_TAKEN",
		]
	):
		status = CONFLICT
	elif problem == "ANNOUNCEMENT_RATE_LIMITED":
		# Unlike for too many requests, it doesn't say how long to wait.
		status = TOO_MANY_REQUESTS
	var refusal := {"error": problem, "message": "refused for the alliance"}
	return Answer.of(status, JSON.stringify(refusal))


func _name_of(request: Request, steps: PackedStringArray) -> String:
	return "%s %s" % [request.method, "/".join(steps)]


func _found(player: FakePlayer, request: Request, now_ms: int) -> String:
	var body: Dictionary = request.body
	var alliance_name: String = body.name
	var tag: String = body.get("tag", "")
	var problem := _alliances.problem(player.base.id, alliance_name, tag, now_ms)
	if problem:
		return problem

	var alliance := _alliances.found(player.base.id, alliance_name, tag, now_ms)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _leave(player: FakePlayer, request: Request, now_ms: int) -> String:
	if not _alliances.find_of(player.base.id):
		return "NOT_IN_ALLIANCE"

	_alliances.leave(player.base.id, now_ms)
	player.results[request.key] = _alliances.to_view(player.base.id)
	return ""


func _ask(player: FakePlayer, request: Request, now_ms: int) -> String:
	var alliance_id: String = request.body.allianceId
	var problem := _alliances.problem_with_asking(player.base.id, alliance_id, now_ms)
	if problem:
		return problem

	player.results[request.key] = _alliances.ask(player.base.id, alliance_id, now_ms)
	return ""


func _take_back(player: FakePlayer, request: Request, _now_ms: int) -> String:
	if not _alliances.take_back(player.base.id):
		return "UNKNOWN_REQUEST"

	player.results[request.key] = _alliances.to_view(player.base.id)
	return ""


func _decide(player: FakePlayer, request: Request, now_ms: int, is_approved: bool) -> String:
	var asking_id: String = request.body.baseId
	var problem := _alliances.problem_with_deciding(player.base.id, asking_id, is_approved)
	if problem:
		return problem

	player.results[request.key] = _alliances.decide(player.base.id, asking_id, is_approved, now_ms)
	return ""


func _describe(player: FakePlayer, request: Request, _now_ms: int) -> String:
	var description: String = request.body.description
	var problem := _alliances.problem_with_describing(player.base.id, description)
	if problem:
		return problem

	var alliance := _alliances.find_of(player.base.id)
	alliance.description = description
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _kick(player: FakePlayer, request: Request, now_ms: int) -> String:
	var member_id: String = request.body.baseId
	var problem := _alliances.problem_with_kicking(player.base.id, member_id)
	if problem:
		return problem

	_alliances.leave(member_id, now_ms)
	var alliance := _alliances.find_of(player.base.id)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _hand_over(player: FakePlayer, request: Request, now_ms: int) -> String:
	var member_id: String = request.body.baseId
	var problem := _alliances.problem_with_heir(player.base.id, member_id)
	if problem:
		return problem

	var alliance := _alliances.find_of(player.base.id)
	_alliances.hand_over(alliance, member_id, now_ms)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _set_rank(player: FakePlayer, request: Request, now_ms: int) -> String:
	var member_id: String = request.body.baseId
	var rank_id: String = request.body.rankId
	var problem := _alliances.problem_with_rank(player.base.id, member_id, rank_id)
	if problem:
		return problem

	_alliances.set_rank(member_id, rank_id, now_ms)
	var alliance := _alliances.find_of(player.base.id)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _set_title(player: FakePlayer, request: Request, now_ms: int) -> String:
	var member_id: String = request.body.baseId
	# Null takes it away.
	var title: Variant = request.body.titleId
	var title_id: String = title if title else ""
	var problem := _alliances.problem_with_title(player.base.id, member_id, title_id)
	if problem:
		return problem

	_alliances.set_title(member_id, title_id, now_ms)
	var alliance := _alliances.find_of(player.base.id)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _disband(player: FakePlayer, request: Request, now_ms: int) -> String:
	var problem := _alliances.problem_with_ending(player.base.id)
	if problem:
		return problem

	_alliances.end(_alliances.find_of(player.base.id), now_ms)
	player.results[request.key] = _alliances.to_view(player.base.id)
	return ""


func _announce(player: FakePlayer, request: Request, now_ms: int) -> String:
	var text: String = request.body.text
	var problem := _alliances.problem_with_announcing(player.base.id, text, now_ms)
	if problem:
		return problem

	player.results[request.key] = _alliances.announce(player.base.id, text, now_ms)
	return ""


## The base only changes, and is only saved, when it gets something.
func _claim(player: FakePlayer, request: Request, now_ms: int) -> String:
	var credited := {"resources": {}, "items": {}}
	var reward := _alliances.take_rewards(player.base.id, now_ms)
	if reward:
		player.base = player.base.settled_to(now_ms)
		credited = player.base.give(reward)
	player.results[request.key] = credited
	return ""
