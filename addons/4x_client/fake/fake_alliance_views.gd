extends RefCounted
## What players read about alliances on the fake server, with the engine's answers and refusals. The
## rules are in `fake_alliances.gd`.

const Answer := preload("../connection/answer.gd")
const FakeAllianceOrders := preload("fake_alliance_orders.gd")
const FakeAlliances := preload("fake_alliances.gd")
const FakeBuildHelp := preload("fake_build_help.gd")
const FakeJoinRequests := preload("fake_join_requests.gd")
const JsonText := preload("../shared/json_text.gd")

const FOUND := 200

const CURSOR := "?after="

var _alliances: FakeAlliances
var _build_help: FakeBuildHelp


func _init(alliances: FakeAlliances, build_help: FakeBuildHelp) -> void:
	_alliances = alliances
	_build_help = build_help


## Any alliance, by its id.
func look_up(alliance_id: String) -> Answer:
	if not FakeJoinRequests.is_id(alliance_id):
		return FakeAllianceOrders.refuse("BAD_REQUEST")
	var alliance := _alliances.find(alliance_id)
	if not alliance:
		return FakeAllianceOrders.refuse("UNKNOWN_ALLIANCE")

	return _give(_alliances.alliance_to_view(alliance))


## `where` is the path under the base. Null for one that isn't about its alliance.
func answer(base_id: String, where: String, now_ms: int) -> Answer:
	match where.get_slice("?", 0):
		"alliance":
			return _give(_alliances.to_view(base_id))
		"alliance/requests":
			return _show_requests(base_id)
		"alliance/announcements":
			return _show_announcements(base_id, where)
		"alliance/rewards":
			return _give(_alliances.rewards_to_view(base_id, now_ms))
		"alliance/build-help":
			return _show_build_help(base_id, now_ms)
	return null


func _show_requests(base_id: String) -> Answer:
	var alliance := _alliances.find_of(base_id)
	if not alliance:
		return FakeAllianceOrders.refuse("NOT_IN_ALLIANCE")

	return _give(_alliances.requests_to_view(alliance))


func _show_announcements(base_id: String, where: String) -> Answer:
	var cursor := where.get_slice(CURSOR, 1).uri_decode() if CURSOR in where else ""
	var problem := _alliances.problem_with_reading(base_id, cursor)
	if problem:
		return FakeAllianceOrders.refuse(problem)

	return _give(_alliances.announcements_to_view(base_id, cursor))


func _show_build_help(base_id: String, now_ms: int) -> Answer:
	var problem := _build_help.problem_with_reading(base_id)
	if problem:
		return FakeAllianceOrders.refuse(problem)

	return _give(_build_help.to_view(base_id, now_ms))


func _give(content: Dictionary) -> Answer:
	return Answer.of(FOUND, JsonText.of(content, true))
