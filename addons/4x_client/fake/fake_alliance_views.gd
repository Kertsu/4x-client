extends RefCounted
## What players read about alliances on the fake server, with the engine's answers and refusals. The
## rules are in `fake_alliances.gd`.

const Answer := preload("../connection/answer.gd")
const FakeAllianceOrders := preload("fake_alliance_orders.gd")
const FakeAlliances := preload("fake_alliances.gd")
const FakeJoinRequests := preload("fake_join_requests.gd")
const JsonText := preload("../shared/json_text.gd")

const FOUND := 200

const CURSOR := "?after="

var _alliances: FakeAlliances


func _init(alliances: FakeAlliances) -> void:
	_alliances = alliances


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
			var alliance := _alliances.find_of(base_id)
			if not alliance:
				return FakeAllianceOrders.refuse("NOT_IN_ALLIANCE")
			return _give(_alliances.requests_to_view(alliance))
		"alliance/announcements":
			return _show_announcements(base_id, where)
		"alliance/rewards":
			return _give(_alliances.rewards_to_view(base_id, now_ms))
	return null


func _show_announcements(base_id: String, where: String) -> Answer:
	var cursor := where.get_slice(CURSOR, 1).uri_decode() if CURSOR in where else ""
	var problem := _alliances.problem_with_reading(base_id, cursor)
	if problem:
		return FakeAllianceOrders.refuse(problem)

	return _give(_alliances.announcements_to_view(base_id, cursor))


func _give(content: Dictionary) -> Answer:
	return Answer.of(FOUND, JsonText.of(content, true))
