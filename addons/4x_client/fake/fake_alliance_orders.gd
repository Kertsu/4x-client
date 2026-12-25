extends RefCounted
## What players order about alliances on the fake server. It reads the requests, keeps the engine's
## answers and refuses, and the rules are in `fake_alliances.gd`.

const Answer := preload("../connection/answer.gd")
const Fact := preload("fact.gd")
const FakeAlliance := preload("fake_alliance.gd")
const FakeAlliances := preload("fake_alliances.gd")
const FakeBase := preload("fake_base.gd")
const FakeBuildHelp := preload("fake_build_help.gd")
const FakePlayer := preload("fake_player.gd")
const FoundingRules := preload("../alliance/founding_rules.gd")
const IdentityRules := preload("../alliance/identity_rules.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")
const Uuid := preload("../shared/uuid.gd")

const BAD_REQUEST := 400
const NOT_FOUND := 404
const CONFLICT := 409
const TOO_MANY_REQUESTS := 429

## What the engine calls it, for quests and events and in the inbox.
const TAG_CHANGED := "alliance.tagChanged"
const MEMBER_JOINED := "alliance.memberJoined"
## How the engine says that somebody was let in after asking. It has other ways, and here is none.
const BY_REQUEST := "request"
## What stands in `_orders` for the id of a request for help.
const ANY_ID := "*"
## Where that id is in the path.
const ID_STEP := 2

var _pack: Pack
var _alliances: FakeAlliances
var _build_help: FakeBuildHelp
## Everybody who has signed in, by their secret.
var _players: Dictionary[String, FakePlayer]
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
	"PATCH alliance/identity": _change_identity,
	"POST alliance/kick": _kick,
	"POST alliance/leader": _hand_over,
	"POST alliance/rank": _set_rank,
	"POST alliance/title": _set_title,
	"POST alliance/disband": _disband,
	"POST alliance/announcements": _announce,
	"POST alliance/rewards/claim": _claim,
	"POST alliance/build-help": _ask_for_help,
	"POST alliance/build-help/*/help": _help,
}


func _init(
	pack: Pack,
	alliances: FakeAlliances,
	build_help: FakeBuildHelp,
	players: Dictionary[String, FakePlayer]
) -> void:
	_pack = pack
	_alliances = alliances
	_build_help = build_help
	_players = players
	alliances.joined.connect(_tell_of_newcomer)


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
	if (
		problem
		in [
			"UNKNOWN_ALLIANCE",
			"UNKNOWN_REQUEST",
			"ALLIANCE_BUILD_HELP_DISABLED",
			"UNKNOWN_ACTIVE_UPGRADE",
			"UNKNOWN_BUILD_HELP_REQUEST",
		]
	):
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
			"IDENTITY_COOLDOWN",
			"INSUFFICIENT_RESOURCES",
			"INSUFFICIENT_ITEMS",
			"BUILD_HELP_ALREADY_REQUESTED",
			"BUILD_HELP_SELF",
			"BUILD_HELP_ALREADY_GIVEN",
			"BUILD_HELP_LIMIT_REACHED",
		]
	):
		status = CONFLICT
	elif problem == "ANNOUNCEMENT_RATE_LIMITED":
		# Unlike for too many requests, it doesn't say how long to wait.
		status = TOO_MANY_REQUESTS
	var refusal := {"error": problem, "message": "refused for the alliance"}
	return Answer.of(status, JSON.stringify(refusal))


func _name_of(request: Request, steps: PackedStringArray) -> String:
	var path := steps.duplicate()
	if path.size() > ID_STEP and path[1] == "build-help":
		path[ID_STEP] = ANY_ID
	return "%s %s" % [request.method, "/".join(path)]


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
	var asking_id := _base_id_in(request)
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


## Whoever changes it pays, once for both. The base is only saved when something is new.
func _change_identity(player: FakePlayer, request: Request, now_ms: int) -> String:
	var body: Dictionary = request.body
	var name: String = body.get(IdentityRules.NAME, "")
	var tag: String = body.get(IdentityRules.TAG, "")
	if not FoundingRules.too_long([name, tag]).is_empty():
		return "BAD_REQUEST"
	var alliance := _alliances.find_of(player.base.id)
	if not alliance:
		return "NOT_IN_ALLIANCE"

	var settled := player.base.settled_to(now_ms)
	var new := IdentityRules.changes(name, tag, alliance.name, alliance.tag)
	var problem := _alliances.problem_with_identity(settled, new, now_ms)
	if problem:
		return problem

	if not new.is_empty():
		var old_tag := alliance.tag
		_alliances.set_identity(alliance, new, now_ms)
		settled.pay(_pack.alliance.identity_cost, _pack.alliance.identity_item_cost, 1)
		player.base = settled
		if alliance.tag != old_tag:
			_tell_of_tag(alliance, old_tag, settled, now_ms)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


## It counts for the one who did it, and every member who plays gets a report.
func _tell_of_tag(alliance: FakeAlliance, old_tag: String, by: FakeBase, now_ms: int) -> void:
	by.note(Fact.new(TAG_CHANGED, now_ms, {"oldTag": old_tag, "newTag": alliance.tag}))
	var payload := {
		"allianceId": alliance.id,
		# The engine has null for what isn't there.
		"oldTag": null,
		"newTag": alliance.tag,
		"byBaseId": by.id,
	}
	if old_tag:
		payload["oldTag"] = old_tag
	_tell_members(alliance, TAG_CHANGED, now_ms, payload, "allianceId")


## Every member who plays gets a report, the new one too.
func _tell_of_newcomer(alliance: FakeAlliance, base_id: String, now_ms: int) -> void:
	var payload := {"allianceId": alliance.id, "baseId": base_id, "joinedBy": BY_REQUEST}
	_tell_members(alliance, MEMBER_JOINED, now_ms, payload, "baseId")


## The report takes the place of the one before with the same under `key`, see `fake_reports.gd`.
func _tell_members(
	alliance: FakeAlliance, kind: String, now_ms: int, payload: Dictionary, key: String
) -> void:
	var report_id := Uuid.random()
	for member: FakePlayer in _players.values():
		if member.base.id in alliance.joined_ms:
			member.base.reports.replace(report_id, kind, now_ms, payload, key)


func _kick(player: FakePlayer, request: Request, now_ms: int) -> String:
	var member_id := _base_id_in(request)
	var problem := _alliances.problem_with_kicking(player.base.id, member_id)
	if problem:
		return problem

	_alliances.leave(member_id, now_ms)
	var alliance := _alliances.find_of(player.base.id)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _hand_over(player: FakePlayer, request: Request, now_ms: int) -> String:
	var member_id := _base_id_in(request)
	var problem := _alliances.problem_with_heir(player.base.id, member_id)
	if problem:
		return problem

	var alliance := _alliances.find_of(player.base.id)
	_alliances.hand_over(alliance, member_id, now_ms)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _set_rank(player: FakePlayer, request: Request, now_ms: int) -> String:
	var member_id := _base_id_in(request)
	var rank_id: String = request.body.rankId
	var problem := _alliances.problem_with_rank(player.base.id, member_id, rank_id)
	if problem:
		return problem

	_alliances.set_rank(member_id, rank_id, now_ms)
	var alliance := _alliances.find_of(player.base.id)
	player.results[request.key] = _alliances.alliance_to_view(alliance)
	return ""


func _set_title(player: FakePlayer, request: Request, now_ms: int) -> String:
	var member_id := _base_id_in(request)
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


## The base that an order is about. Capital letters make no difference.
func _base_id_in(request: Request) -> String:
	var base_id: String = request.body.baseId
	return base_id.to_lower()


## The base only changes, and is only saved, when it gets something.
func _claim(player: FakePlayer, request: Request, now_ms: int) -> String:
	var credited := {"resources": {}, "items": {}}
	var reward := _alliances.take_rewards(player.base.id, now_ms)
	if reward:
		player.base = player.base.settled_to(now_ms)
		credited = player.base.give(reward)
	player.results[request.key] = credited
	return ""


func _ask_for_help(player: FakePlayer, request: Request, now_ms: int) -> String:
	var body: Dictionary = request.body
	var view := {}
	var problem := _build_help.ask(player, body, now_ms, view)
	if not problem:
		player.results[request.key] = view
	return problem


## The engine has nothing to say about a help that worked.
func _help(player: FakePlayer, request: Request, now_ms: int) -> String:
	var wish_id := request.path.split("/", false)[ID_STEP + 2]
	var problem := _build_help.help(player.base.id, wish_id, now_ms)
	if not problem:
		player.results[request.key] = {}
	return problem
