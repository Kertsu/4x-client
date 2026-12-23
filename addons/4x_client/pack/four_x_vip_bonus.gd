class_name FourXVipBonus
extends FourXBonus
## What a VIP level gives.

## What the player can claim every day on this level. Null when it gives nothing.
var daily_reward: FourXReward:
	get:
		return _copy_of(_daily_reward)

var _daily_reward: FourXReward


func _init(entry: JsonRecord) -> void:
	super(entry)
	if entry.has("dailyReward"):
		_daily_reward = FourXReward.of(entry.record("dailyReward"))


## Everybody who asks gets one of their own, because a reward can be changed.
static func _copy_of(reward: FourXReward) -> FourXReward:
	if not reward:
		return null

	var copy := FourXReward.new()
	copy.resources = reward.resources.duplicate()
	copy.items = reward.items.duplicate()
	return copy
