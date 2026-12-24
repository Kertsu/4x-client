extends GutTest

const GameDay := preload("res://addons/4x_client/time/game_day.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const VipStatus := preload("res://addons/4x_client/vip/vip_status.gd")

const DAY_STARTS_AT_HOUR := 4

var problems: Array[String]


func before_each() -> void:
	problems = []


func test_takes_the_level_and_what_it_grants() -> void:
	var grants := {"buildQueues": 1, "rename": 1}
	var status := _status({"nextLevelPoints": 300, "bonuses": {"grants": grants}})

	assert_eq(problems, [])
	assert_eq([status.level, status.points, status.next_level_points], [2, 120, 300])
	assert_eq(status.grants, grants)
	assert_eq(status.old_from_ms, VipStatus.NEVER_MS)


func test_the_last_level_has_no_next_one() -> void:
	var status := _status({"nextLevelPoints": null, "bonuses": {"grants": {}}})

	assert_eq(problems, [])
	assert_eq(status.next_level_points, VipStatus.NO_NEXT_LEVEL)


func test_says_what_is_missing() -> void:
	VipStatus.of(JsonRecord.of({"level": 1}, "", problems), 0, 0)

	assert_eq(
		problems,
		[
			"points should be a number",
			"bonuses should be an object",
			"dailyClaimed should be true or false",
		]
	)


## The level stays true, whatever the day.
func test_only_the_claim_belongs_to_a_day() -> void:
	var day_start_ms := DAY_STARTS_AT_HOUR * GameDay.MS_PER_HOUR
	var status := _status({"dailyClaimed": true}, day_start_ms + GameDay.UNSURE_MS)

	assert_true(status.is_daily_claimed)
	assert_eq(status.daily_old_from_ms, day_start_ms + GameDay.MS_PER_DAY)
	assert_eq(status.old_from_ms, VipStatus.NEVER_MS)
	# In the first minute, a server whose clock is behind can still mean the day before.
	status = _status({"dailyClaimed": true}, day_start_ms)
	assert_eq(status.daily_old_from_ms, day_start_ms + GameDay.UNSURE_MS)


func _status(fields: Dictionary, at_ms: int = 0) -> VipStatus:
	var answer := fields.merged(
		{"level": 2, "points": 120, "dailyClaimed": false, "bonuses": {"grants": {}}}
	)
	return VipStatus.of(JsonRecord.of(answer, "", problems), at_ms, DAY_STARTS_AT_HOUR)
