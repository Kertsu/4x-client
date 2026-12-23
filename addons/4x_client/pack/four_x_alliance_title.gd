class_name FourXAllianceTitle
extends RefCounted
## A title of the content pack that the leader of an alliance can give to its members, such as a
## post with few seats. What it is called is the game's own text.

const IntervalReward := preload("interval_reward.gd")
const JsonRecord := preload("../shared/json_record.gd")

var id: String:
	get:
		return _id
## How many members of one alliance can have it at once.
var seats: int:
	get:
		return _seats
## The lowest rank that a member needs for it. Empty when any will do.
var min_rank_id: String:
	get:
		return _min_rank_id
## What it pays a member who has it, after each whole [member reward_interval_seconds]. Null for a
## title that pays nothing. What waits for the player is in [method FourXAlliances.rewards].
var reward: FourXReward:
	get:
		return _pay.reward() if _pay else null
## How long a member has to have it for each [member reward], in seconds. 0 for one that pays
## nothing.
var reward_interval_seconds: int:
	get:
		return _pay.interval_seconds if _pay else 0

var _id: String
var _seats: int
var _min_rank_id: String
## Null for one that pays nothing.
var _pay: IntervalReward


func _init(entry: JsonRecord) -> void:
	_id = entry.text("id")
	_seats = entry.whole_number("seats")
	_min_rank_id = entry.text("minRank", "")
	if entry.has("reward"):
		_pay = IntervalReward.new(entry.record("reward"))
