extends RefCounted
## What a rank or a title of the content pack pays, and how often.

const JsonRecord := preload("../shared/json_record.gd")

var interval_seconds: int

var _reward: FourXReward


## `entry` is the `reward` of the pack.
func _init(entry: JsonRecord) -> void:
	interval_seconds = entry.whole_number("intervalSeconds")
	_reward = FourXReward.of(entry)


## Everybody who asks gets one of their own, because a reward can be changed.
func reward() -> FourXReward:
	return _reward.copy()
