extends RefCounted
## The days, weeks and months of the game, after which something starts over.

const GameDay := preload("game_day.gd")

## The engine's words for how often something starts over. Any other means never.
const DAILY := "daily"
const WEEKLY := "weekly"
const MONTHLY := "monthly"

const NEVER_MS := 9_223_372_036_854_775_807

const WEEKDAYS := ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

## Day 0 was a Thursday.
const FIRST_WEEKDAY := 4
const FIRST_YEAR := 1970

const DAYS_IN_YEAR := 365
const DAYS_IN_MONTHS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const FEBRUARY := 1


## When the day, week or month that `at_ms` is in ends, which is when the next one starts. A week
## starts on the day `week_starts_on` and a month on the 1st, at the hour that every day does.
static func end_ms(kind: String, at_ms: int, starts_at_hour: int, week_starts_on: String) -> int:
	if kind not in [DAILY, WEEKLY, MONTHLY]:
		return NEVER_MS
	if kind == MONTHLY:
		return _month_end_ms(at_ms, starts_at_hour)

	var day_end_ms := GameDay.end_ms(at_ms, starts_at_hour)
	if kind == DAILY:
		return day_end_ms

	var weekday := GameDay.number(at_ms, starts_at_hour) + FIRST_WEEKDAY
	var days_into_week := posmod(weekday - WEEKDAYS.find(week_starts_on), WEEKDAYS.size())
	return day_end_ms + (WEEKDAYS.size() - 1 - days_into_week) * GameDay.MS_PER_DAY


## The first end after `at_ms`, when a day, week or month of the game ended at `ended_ms`. That says
## at what hour and on which day they start, so nothing of the pack is needed.
static func next_end_ms(kind: String, ended_ms: int, at_ms: int) -> int:
	if kind == MONTHLY:
		return _month_end_ms(at_ms, ended_ms % GameDay.MS_PER_DAY / GameDay.MS_PER_HOUR)

	var length_ms := _length_ms(kind)
	return ended_ms + ((at_ms - ended_ms) / length_ms + 1) * length_ms


## When the day or week that ended at `ended_ms` began.
static func start_ms(kind: String, ended_ms: int) -> int:
	return ended_ms - _length_ms(kind)


## Of a day or a week. Months differ.
static func _length_ms(kind: String) -> int:
	return GameDay.MS_PER_DAY * (WEEKDAYS.size() if kind == WEEKLY else 1)


static func _month_end_ms(at_ms: int, starts_at_hour: int) -> int:
	var year := FIRST_YEAR
	var days_into_year := GameDay.number(at_ms, starts_at_hour)
	while days_into_year >= DAYS_IN_YEAR + _leap_days_in(year):
		days_into_year -= DAYS_IN_YEAR + _leap_days_in(year)
		year += 1

	var days_left := -days_into_year
	for month: int in DAYS_IN_MONTHS.size():
		days_left += DAYS_IN_MONTHS[month] + (_leap_days_in(year) if month == FEBRUARY else 0)
		if days_left > 0:
			break
	return GameDay.end_ms(at_ms, starts_at_hour) + (days_left - 1) * GameDay.MS_PER_DAY


static func _leap_days_in(year: int) -> int:
	var is_leap_year := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	return 1 if is_leap_year else 0
