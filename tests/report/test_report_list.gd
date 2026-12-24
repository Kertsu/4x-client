extends GutTest
## What the client makes of the engine's answer about the inbox.

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const ReportList := preload("res://addons/4x_client/report/report_list.gd")

const MOMENT := "2026-03-03T12:00:00.000Z"
const MOMENT_MS := 1_772_539_200_000

const OWN_ID := "own"


func test_a_fight_has_everything_the_server_said() -> void:
	var report := _only_march(_fight())
	assert_eq([report.id, report.kind, report.happened_ms], ["one", "march.fought", MOMENT_MS])
	assert_eq([report.march_id, report.spawn_id], ["m1", "den"])
	assert_eq([report.encounter_id, report.level], ["wolves", 2])
	assert_eq(report.outcome, FourXMarch.WON)
	assert_eq(report.losses, {"guard": 3})
	assert_eq(report.enemy_losses, {"wolf": 5})
	assert_eq(report.payload.keys(), _fight().keys())


## The engine leaves the wounded out when there are none.
func test_says_who_of_the_fallen_was_only_wounded() -> void:
	assert_eq(_only_march(_fight()).wounded, {})
	var report := _only_march(_fight({"wounded": {"guard": 2.0}}))
	assert_eq([report.losses, report.wounded], [{"guard": 3}, {"guard": 2}])


## In a march the items are among the resources, and everywhere else beside them.
func test_a_reward_is_the_same_thing_in_every_kind() -> void:
	var march := _only_march(_fight({"reward": {"food": 30.9, "wood": 0, "items": {"key": 2}}}))
	assert_eq(march.reward.resources, {"food": 30, "wood": 0})
	assert_eq(march.reward.items, {"key": 2})

	var written := {"resources": {"food": 30.9, "wood": 0}, "items": {"key": 2}}
	for kind: String in [
		FourXReport.PURCHASE, FourXReport.QUEST, FourXReport.EVENT, FourXReport.VIP_DAILY_REWARD
	]:
		var report := _only(kind, {"reward": written})
		assert_eq(report.reward.resources, {"food": 30, "wood": 0}, kind)
		assert_eq(report.reward.items, {"key": 2}, kind)


func test_knows_every_outcome_of_a_march() -> void:
	for winner: String in ["attacker", "defender", "draw"]:
		var result := {"outcome": "fought", "winner": winner, "attackerLosses": {}}
		var expected: String = {
			"attacker": FourXMarch.WON, "defender": FourXMarch.LOST, "draw": FourXMarch.DRAW
		}[winner]
		assert_eq(_only_march(_fight({"result": result})).outcome, expected)
	for outcome: String in [FourXMarch.NO_TARGET, FourXMarch.RECALLED]:
		var payload := _fight({"result": {"outcome": outcome}, "reward": {}})
		var report := _only_march(payload, "march.%s" % outcome)
		assert_eq([report.outcome, report.losses, report.enemy_losses], [outcome, {}, {}])


## Such as an attack on another base. It has no place on the map to name, and no hostile army.
func test_a_march_against_something_else_is_a_plain_report() -> void:
	var payload := _fight({"spawnId": null, "encounterId": null, "level": null})
	var report := _only("march.fought", payload)
	assert_false(report is FourXMarchReport)
	assert_eq(report.payload, payload)


func test_a_kind_it_does_not_know_comes_with_its_payload() -> void:
	var payload := {"deep": [{"in": {"it": 1.5}}], "reward": {"food": 3.0}}
	var report := _only("moon.landed", payload)
	assert_eq([report.kind, report.payload], ["moon.landed", payload])
	assert_eq([report.reward.resources, report.reward.items], [{}, {}])


## Each of them still comes, with all that was written, and so do the others.
func test_a_strange_payload_spoils_no_other_report() -> void:
	var strange: Array[Dictionary] = [
		_entry("march.fought", {}),
		_entry("march.fought", {"spawnId": 7}),
		_entry("march.fought", _fight({"result": null})),
		_entry("march.fought", _fight({"result": {"outcome": "fought", "winner": 3}})),
		_entry("march.fought", _fight({"reward": [1]})),
		_entry("march.fought", _fight({"reward": {"food": "much"}})),
		_entry("march.fought", _fight({"reward": {"items": 5}})),
		_entry("march.fought", null),
		_entry("store.purchased", {}),
		_entry("store.purchased", {"reward": "a lot"}),
		_entry("quest.rewarded", {"reward": {"resources": {"food": 1, "wood": "x"}}}),
		_entry("signIn.claimed", "today"),
		_entry("base.attacked", {"profiles": [1]}),
		_entry("base.attacked", {"profiles": {"a": "Ada", "b": {"name": "Bo"}}}),
	]
	var problems: Array[String] = []
	var reports := _read(strange + [_entry("march.fought", _fight())], problems).reports
	assert_eq(problems, [])
	assert_eq(reports.size(), strange.size() + 1)
	for index: int in strange.size():
		var report := reports[index]
		assert_false(report is FourXMarchReport, "%d" % index)
		assert_eq([report.reward.resources, report.reward.items], [{}, {}], "%d" % index)
		assert_eq(report.players, [], "%d" % index)
		if strange[index]["payload"] is Dictionary:
			assert_eq([report.payload], [strange[index]["payload"]])
	assert_true(reports[-1] is FourXMarchReport)


func test_says_who_else_was_in_it() -> void:
	var profiles := {
		OWN_ID: {"name": "Me", "avatar": "first", "allianceTag": null},
		"other": {"name": "Ada", "avatar": "second", "allianceTag": "TAG"},
		"third": {"name": "Bo", "avatar": "first", "allianceTag": null},
	}
	var players := _only("base.attacked", {"profiles": profiles}).players
	assert_eq(players.size(), 2)
	assert_eq([players[0].base_id, players[0].name], ["other", "Ada"])
	assert_eq([players[0].avatar, players[0].alliance_tag], ["second", "TAG"])
	assert_eq([players[1].name, players[1].alliance_tag], ["Bo", ""])


func test_says_which_ones_are_read() -> void:
	var read := _entry("signIn.claimed", {}).merged({"id": "read", "read": true}, true)
	var list := _read([_entry("march.fought", _fight()), read])
	assert_eq(list.reports.map(func(each: FourXReport) -> bool: return each.is_read), [false, true])
	assert_true(list.reports[1].seen_by(OWN_ID).is_read)
	assert_eq(
		[list.ids(), list.read_ids(), list.unread_ids()], [["one", "read"], ["read"], ["one"]]
	)


## The ids are texts, and only the server knows how it sorts them.
func test_keeps_the_order_of_the_server() -> void:
	var entries: Array[Dictionary] = []
	for id: String in ["b", "a", "C", "purchase:x:9", "purchase:x:10"]:
		entries.append(_entry("signIn.claimed", {}).merged({"id": id}, true))
	assert_eq(
		_read(entries).reports.map(func(report: FourXReport) -> String: return report.id),
		["b", "a", "C", "purchase:x:9", "purchase:x:10"]
	)


func test_what_a_game_does_to_a_report_stays_with_it() -> void:
	var profiles := {"other": {"name": "Ada", "avatar": "second", "allianceTag": null}}
	var payload := _fight({"profiles": profiles, "wounded": {"guard": 1.0}})
	var list := _read([_entry("march.fought", payload.duplicate(true))])
	var report: FourXMarchReport = list.reports[0].seen_by(OWN_ID)
	report.id = "mine"
	report.losses["guard"] = 99
	report.wounded["guard"] = 99
	report.enemy_losses.clear()
	report.reward.resources["food"] = 99
	report.reward.items["key"] = 99
	report.players[0].name = "Eve"
	report.players.clear()
	var result: Dictionary = report.payload["result"]
	result["winner"] = "me"

	var again: FourXMarchReport = list.reports[0].seen_by(OWN_ID)
	assert_eq(again.id, "one")
	assert_eq([again.losses, again.enemy_losses], [{"guard": 3}, {"wolf": 5}])
	assert_eq(again.wounded, {"guard": 1})
	assert_eq([again.reward.resources, again.reward.items], [{"food": 30}, {}])
	assert_eq(again.players[0].name, "Ada")
	assert_eq([again.payload], [payload])


func test_is_old_after_a_minute_or_when_the_server_pays() -> void:
	assert_eq(_read([]).old_from_ms, MOMENT_MS + 60_000)
	assert_eq(_read([], [], MOMENT_MS + 5_000).old_from_ms, MOMENT_MS + 5_000)
	assert_eq(_read([], [], MOMENT_MS + 90_000).old_from_ms, MOMENT_MS + 60_000)


## The numbers are floats, like in every answer.
func _fight(other: Dictionary = {}) -> Dictionary:
	var payload := {
		"marchId": "m1",
		"spawnId": "den",
		"encounterId": "wolves",
		"level": 2.0,
		"targetBaseId": null,
		"nodeId": null,
		"result":
		{
			"outcome": "fought",
			"winner": "attacker",
			"rounds": 4.0,
			"attackerLosses": {"guard": 3.0, "archer": 0.0},
			"defenderLosses": {"wolf": 5.0},
		},
		"reward": {"food": 30.0},
	}
	return payload.merged(other, true)


func _entry(kind: String, payload: Variant) -> Dictionary:
	return {"id": "one", "type": kind, "at": MOMENT, "payload": payload, "read": false}


## The server pays for quests at `pays_ms`.
func _read(
	entries: Array, problems: Array[String] = [], pays_ms: int = ReportList.NEVER_MS
) -> ReportList:
	var next_payment := func(_after_ms: int) -> int: return pays_ms
	return ReportList.of(JsonRecord.of({"reports": entries}, "", problems), MOMENT_MS, next_payment)


func _only(kind: String, payload: Dictionary) -> FourXReport:
	return _read([_entry(kind, payload)]).reports[0].seen_by(OWN_ID)


func _only_march(payload: Dictionary, kind: String = "march.fought") -> FourXMarchReport:
	return _only(kind, payload)
