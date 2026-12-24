extends RefCounted
## Makes a report of what the server wrote down.
##
## What the engine says about something depends on its kind, and another version can say it in
## another way. So what can't be read is left out of that one report, which still has all of it in
## `payload`.

const JsonRecord := preload("../shared/json_record.gd")
const MarchResult := preload("../base/march_result.gd")

## Marches, when they went to a hostile army.
const MARCH_KINDS: Array[String] = ["march.fought", "march.no-target", "march.recalled"]
## Kinds that say what the base got as `{ resources, items }`.
const REWARDING_KINDS: Array[String] = [
	FourXReport.PURCHASE, FourXReport.QUEST, FourXReport.EVENT, FourXReport.VIP_DAILY_REWARD
]


static func read(entry: JsonRecord) -> FourXReport:
	var kind := entry.text("type")
	var written: Variant = entry.raw("payload")
	var payload: Dictionary = written if written is Dictionary else {}

	var report := _find_march(payload) if kind in MARCH_KINDS else null
	if not report:
		report = FourXReport.new()
	report.id = entry.text("id")
	report.kind = kind
	report.happened_ms = entry.moment_ms("at")
	report.is_read = entry.flag("read")
	report.payload = payload
	report.players = _players_in(payload)
	if kind in REWARDING_KINDS:
		report.reward = _reward_in(payload)
	return report


## Null when it didn't go to a hostile army, or can't be read.
static func _find_march(payload: Dictionary) -> FourXReport:
	var problems: Array[String] = []
	var entry := JsonRecord.of(payload, "", problems)
	var report := FourXMarchReport.new()
	report.march_id = entry.text("marchId")
	report.spawn_id = entry.text("spawnId")
	report.encounter_id = entry.text("encounterId")
	report.level = entry.whole_number("level")
	var result := MarchResult.of(entry.record("result"))
	report.outcome = result.outcome
	report.losses = result.losses
	report.enemy_losses = result.enemy_losses
	report.wounded = entry.whole_numbers("wounded", {})

	# Here the items are among the resources.
	var written: Variant = payload.get("reward")
	if written is not Dictionary:
		return null
	var amounts: Dictionary = written
	var resources := amounts.duplicate()
	resources.erase("items")
	var reward := {"resources": resources, "items": amounts.get("items")}
	report.reward = FourXReward.of(JsonRecord.of(reward, "reward", problems))
	return report if problems.is_empty() else null


static func _reward_in(payload: Dictionary) -> FourXReward:
	var problems: Array[String] = []
	var reward := FourXReward.of(JsonRecord.of(payload.get("reward"), "reward", problems))
	return reward if problems.is_empty() else FourXReward.new()


static func _players_in(payload: Dictionary) -> Array[FourXReportPlayer]:
	var players: Array[FourXReportPlayer] = []
	var profiles: Variant = payload.get("profiles")
	if profiles is not Dictionary:
		return players

	for base_id: String in profiles:
		var problems: Array[String] = []
		var entry := JsonRecord.of(profiles[base_id], base_id, problems)
		var player := FourXReportPlayer.of(base_id, entry)
		if problems.is_empty():
			players.append(player)
	return players
