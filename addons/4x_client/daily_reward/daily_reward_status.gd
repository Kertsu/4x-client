extends "../part/part_state.gd"
## The daily reward as one answer of the server describes it. The engine calls it the sign-in.

const DailyRewardStatus := preload("daily_reward_status.gd")
const GameDay := preload("../time/game_day.gd")
const JsonRecord := preload("../shared/json_record.gd")

var is_waiting := false
var streak := 0
var next_reward := FourXReward.new()
var next_vip_points := 0


## `at_ms` is when the server said so. It holds until the next game day.
static func of(answer: JsonRecord, at_ms: int, day_starts_at_hour: int) -> DailyRewardStatus:
	var status := DailyRewardStatus.new()
	status.old_from_ms = GameDay.holds_until_ms(at_ms, day_starts_at_hour)
	status.streak = answer.whole_number("streak")

	var is_claimed := answer.flag("claimedToday")
	# A pack without a ladder has no reward at all.
	if answer.has("nextReward"):
		status.is_waiting = not is_claimed
		var next := answer.record("nextReward")
		status.next_reward = FourXReward.of(next.record("reward", {}))
		status.next_vip_points = next.whole_number("vipPoints", 0)
	return status
