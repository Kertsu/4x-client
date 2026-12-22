extends RefCounted
## The days and weeks of the game, after which something starts over.

const GameDay := preload("game_day.gd")

## The engine's words for how often something starts over. Any other means never.
const DAILY := "daily"
const WEEKLY := "weekly"

const NEVER_MS := 9_223_372_036_854_775_807

const WEEKDAYS := ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

## Day 0 was a Thursday.
const FIRST_WEEKDAY := 4


## When the day or week that `at_ms` is in ends, which is when the next one starts. A week starts on
## the day `week_starts_on`, at the hour that every day does.
static func end_ms(kind: String, at_ms: int, starts_at_hour: int, week_starts_on: String) -> int:
	if kind not in [DAILY, WEEKLY]:
		return NEVER_MS

	var day_end_ms := GameDay.end_ms(at_ms, starts_at_hour)
	if kind == DAILY:
		return day_end_ms

	var weekday := GameDay.number(at_ms, starts_at_hour) + FIRST_WEEKDAY
	var days_into_week := posmod(weekday - WEEKDAYS.find(week_starts_on), WEEKDAYS.size())
	return day_end_ms + (WEEKDAYS.size() - 1 - days_into_week) * GameDay.MS_PER_DAY
