extends GutTest

const GamePeriod := preload("res://addons/4x_client/time/game_period.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")


## 2026-03-01 is a Sunday.
func test_a_week_ends_on_its_weekday_at_the_hour_of_the_day() -> void:
	assert_eq(_week_end("2026-03-02T03:59:59.999Z", "monday"), "2026-03-02T04:00:00.000Z")
	assert_eq(_week_end("2026-03-02T04:00:00.000Z", "monday"), "2026-03-09T04:00:00.000Z")
	assert_eq(_week_end("2026-03-01T04:00:00.000Z", "monday"), "2026-03-02T04:00:00.000Z")
	assert_eq(_week_end("2026-03-01T03:00:00.000Z", "sunday"), "2026-03-01T04:00:00.000Z")
	assert_eq(_week_end("2026-03-01T04:00:00.000Z", "sunday"), "2026-03-08T04:00:00.000Z")
	assert_eq(_week_end("2026-12-31T12:00:00.000Z", "saturday"), "2027-01-02T04:00:00.000Z")


func test_a_day_ends_every_day() -> void:
	var now := IsoTime.to_unix_ms("2026-03-01T04:00:00.000Z")
	var end := GamePeriod.end_ms(GamePeriod.DAILY, now, 4, "monday")

	assert_eq(IsoTime.from_unix_ms(end), "2026-03-02T04:00:00.000Z")


func test_what_starts_over_neither_daily_nor_weekly_never_does() -> void:
	assert_eq(GamePeriod.end_ms("none", 0, 4, "monday"), GamePeriod.NEVER_MS)


func _week_end(moment: String, week_starts_on: String) -> String:
	var now := IsoTime.to_unix_ms(moment)
	return IsoTime.from_unix_ms(GamePeriod.end_ms(GamePeriod.WEEKLY, now, 4, week_starts_on))
