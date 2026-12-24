extends "../part/part_state.gd"
## The player's VIP level as one answer of the server describes it. Only the player's own orders
## change it, so it doesn't get old by itself. Only whether the daily reward was claimed does, with
## the day.

const GameDay := preload("../time/game_day.gd")
const Grants := preload("../pack/grants.gd")
const JsonRecord := preload("../shared/json_record.gd")
const VipStatus := preload("vip_status.gd")

## For the last level.
const NO_NEXT_LEVEL := 0

var level := 0
var points := 0
## Needed in all for the next level, or `NO_NEXT_LEVEL`.
var next_level_points := NO_NEXT_LEVEL
## What the level lets the base do more of, by the engine's names.
var grants: Dictionary[String, int] = {}
var is_daily_claimed := false
## From this moment on, `is_daily_claimed` may not be true any more.
var daily_old_from_ms := NEVER_MS


## `at_ms` is when the server said so.
static func of(answer: JsonRecord, at_ms: int, day_starts_at_hour: int) -> VipStatus:
	var status := VipStatus.new()
	status.level = answer.whole_number("level")
	status.points = answer.whole_number("points")
	status.next_level_points = answer.whole_number("nextLevelPoints", NO_NEXT_LEVEL)
	status.grants = Grants.of(answer.record("bonuses"))
	status.is_daily_claimed = answer.flag("dailyClaimed")
	status.daily_old_from_ms = GameDay.holds_until_ms(at_ms, day_starts_at_hour)
	return status
