extends RefCounted
## The days of the game, which can start at another hour than midnight.

const MS_PER_HOUR := 3_600_000
const MS_PER_DAY := 24 * MS_PER_HOUR

## How far the clocks of servers, and what the client makes of them, can be apart.
const UNSURE_MS := 60_000


## When the day that `at_ms` is in ends, which is when the next one starts. `starts_at_hour` is in
## UTC, like everything on the server.
static func end_ms(at_ms: int, starts_at_hour: int) -> int:
	return (number(at_ms, starts_at_hour) + 1) * MS_PER_DAY + starts_at_hour * MS_PER_HOUR


## Until when an answer about the day that came at about `at_ms` can be trusted. That is the end of
## the day, but not in its first minute: a server whose clock is a little behind still answers for
## the day before then.
static func holds_until_ms(at_ms: int, starts_at_hour: int) -> int:
	var day_end_ms := end_ms(at_ms, starts_at_hour)
	var unsure_until_ms := day_end_ms - MS_PER_DAY + UNSURE_MS
	return unsure_until_ms if at_ms < unsure_until_ms else day_end_ms


## Counts the days: the next day has the next number.
static func number(at_ms: int, starts_at_hour: int) -> int:
	return (at_ms - starts_at_hour * MS_PER_HOUR) / MS_PER_DAY
