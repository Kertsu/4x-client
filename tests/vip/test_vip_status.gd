extends GutTest

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const VipStatus := preload("res://addons/4x_client/vip/vip_status.gd")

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
	VipStatus.of(JsonRecord.of({"level": 1}, "", problems), 0)

	assert_eq(problems, ["points should be a number", "bonuses should be an object"])


func _status(fields: Dictionary) -> VipStatus:
	var answer := fields.merged({"level": 2, "points": 120, "dailyClaimed": false})
	return VipStatus.of(JsonRecord.of(answer, "", problems), 0)
