class_name FourXVipBonus
extends FourXBonus
## What a VIP level gives.

## What the player can claim every day on this level. Null when it gives nothing.
var daily_reward: FourXReward:
	get:
		# Everybody who asks gets one of their own, because a reward can be changed.
		return _daily_reward.copy() if _daily_reward else null

var _daily_reward: FourXReward


func _init(entry: JsonRecord) -> void:
	super(entry)
	if entry.has("dailyReward"):
		_daily_reward = FourXReward.of(entry.record("dailyReward"))
