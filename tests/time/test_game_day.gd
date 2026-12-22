extends GutTest

const GameDay := preload("res://addons/4x_client/time/game_day.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")


func test_a_day_ends_when_the_next_one_starts() -> void:
	assert_eq(_end("2026-03-01T03:59:59.999Z", 4), "2026-03-01T04:00:00.000Z")
	assert_eq(_end("2026-03-01T04:00:00.000Z", 4), "2026-03-02T04:00:00.000Z")
	assert_eq(_end("2026-12-31T00:00:00.000Z", 0), "2027-01-01T00:00:00.000Z")


func test_counts_the_days() -> void:
	var before := GameDay.number(IsoTime.to_unix_ms("2026-03-01T03:59:59.999Z"), 4)
	var after := GameDay.number(IsoTime.to_unix_ms("2026-03-01T04:00:00.000Z"), 4)

	assert_eq(after - before, 1)


func _end(moment: String, starts_at_hour: int) -> String:
	return IsoTime.from_unix_ms(GameDay.end_ms(IsoTime.to_unix_ms(moment), starts_at_hour))


## A server that is a little behind answers for the day before.
func test_trusts_an_answer_from_the_first_minute_for_that_minute() -> void:
	assert_eq(_holds_until("2026-03-01T04:00:00.000Z", 4), "2026-03-01T04:01:00.000Z")
	assert_eq(_holds_until("2026-03-01T04:00:59.999Z", 4), "2026-03-01T04:01:00.000Z")
	assert_eq(_holds_until("2026-03-01T04:01:00.000Z", 4), "2026-03-02T04:00:00.000Z")


func _holds_until(moment: String, starts_at_hour: int) -> String:
	return IsoTime.from_unix_ms(GameDay.holds_until_ms(IsoTime.to_unix_ms(moment), starts_at_hour))
