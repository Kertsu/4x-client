extends "../part/part_state.gd"
## The player's VIP level as one answer of the server describes it. Only the player's own orders
## change it, so it doesn't get old by itself.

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


static func of(answer: JsonRecord, _at_ms: int) -> VipStatus:
	var status := VipStatus.new()
	status.level = answer.whole_number("level")
	status.points = answer.whole_number("points")
	status.next_level_points = answer.whole_number("nextLevelPoints", NO_NEXT_LEVEL)
	status.grants = Grants.of(answer.record("bonuses"))
	return status
