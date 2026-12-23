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


func test_a_day_and_a_week_began_that_long_before_their_end() -> void:
	var end := IsoTime.to_unix_ms("2026-03-07T04:00:00.000Z")
	var day := GamePeriod.start_ms(GamePeriod.DAILY, end)
	var week := GamePeriod.start_ms(GamePeriod.WEEKLY, end)

	assert_eq(IsoTime.from_unix_ms(day), "2026-03-06T04:00:00.000Z")
	assert_eq(IsoTime.from_unix_ms(week), "2026-02-28T04:00:00.000Z")


func test_any_other_kind_never_starts_over() -> void:
	assert_eq(GamePeriod.end_ms("none", 0, 4, "monday"), GamePeriod.NEVER_MS)


func _week_end(moment: String, week_starts_on: String) -> String:
	var now := IsoTime.to_unix_ms(moment)
	return IsoTime.from_unix_ms(GamePeriod.end_ms(GamePeriod.WEEKLY, now, 4, week_starts_on))


func test_a_month_ends_on_the_first_at_the_hour_of_the_day() -> void:
	assert_eq(_month_end("2026-03-01T03:59:59.999Z"), "2026-03-01T04:00:00.000Z")
	assert_eq(_month_end("2026-03-01T04:00:00.000Z"), "2026-04-01T04:00:00.000Z")
	assert_eq(_month_end("2026-12-31T12:00:00.000Z"), "2027-01-01T04:00:00.000Z")
	assert_eq(_month_end("2026-02-28T12:00:00.000Z"), "2026-03-01T04:00:00.000Z")
	assert_eq(_month_end("1970-01-01T04:00:00.000Z"), "1970-02-01T04:00:00.000Z")


func test_february_is_longer_in_a_leap_year() -> void:
	assert_eq(_month_end("2028-02-29T12:00:00.000Z"), "2028-03-01T04:00:00.000Z")
	assert_eq(_month_end("2028-02-29T04:00:00.000Z"), "2028-03-01T04:00:00.000Z")
	assert_eq(_month_end("2000-02-29T12:00:00.000Z"), "2000-03-01T04:00:00.000Z")
	assert_eq(_month_end("2100-02-28T12:00:00.000Z"), "2100-03-01T04:00:00.000Z")
	assert_eq(_month_end("2100-03-01T12:00:00.000Z"), "2100-04-01T04:00:00.000Z")


## Every day until 2110, with Godot's own calendar.
func test_every_month_ends_when_the_calendar_says_so() -> void:
	for day: int in 140 * 365:
		var at_ms := day * GamePeriod.GameDay.MS_PER_DAY
		var end := Time.get_datetime_dict_from_unix_time(
			GamePeriod.end_ms(GamePeriod.MONTHLY, at_ms, 0, "monday") / 1000
		)
		var date := Time.get_datetime_dict_from_unix_time(at_ms / 1000)
		var next_month: int = date.month % 12 + 1
		if [end.day, end.month, end.hour] != [1, next_month, 0]:
			fail_test("After %s comes %s" % [date, end])
			return
	pass_test("all of them")


## Without a word about the hour and the weekday, which follow from the end that is known.
func test_goes_on_from_an_end_that_is_known() -> void:
	for kind: String in [GamePeriod.DAILY, GamePeriod.WEEKLY, GamePeriod.MONTHLY]:
		var first := IsoTime.to_unix_ms("2026-01-15T12:00:00.000Z")
		var ended := GamePeriod.end_ms(kind, first, 4, "saturday")
		for hours: int in [0, 1, 23, 24, 24 * 7, 24 * 40, 24 * 800]:
			var now := ended + hours * GamePeriod.GameDay.MS_PER_HOUR
			assert_eq(
				GamePeriod.next_end_ms(kind, ended, now),
				GamePeriod.end_ms(kind, now, 4, "saturday")
			)


func _month_end(moment: String) -> String:
	var now := IsoTime.to_unix_ms(moment)
	return IsoTime.from_unix_ms(GamePeriod.end_ms(GamePeriod.MONTHLY, now, 4, "monday"))
