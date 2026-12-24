class_name FourXDailyReward
extends FourXPart
## The reward for coming back every day. It is [member FourXClient.daily_reward].
##
## A new day starts for everybody at once, at the hour the content pack sets, midnight UTC without
## one. The server's clock decides, not the phone's.

const DailyRewardStatus := preload("daily_reward_status.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Pack := preload("../pack/pack.gd")

const PATH := "sign-in"

var _pack: Pack
var _kept: KeptAnswer


func _init(keeper: PartKeeper, pack: Pack) -> void:
	super(keeper)
	_pack = pack
	_kept = keeper.keep(PATH, _to_status)


## Whether today's reward can be claimed.
func is_waiting() -> bool:
	return _status().is_waiting


## How many days in a row were claimed. 0 before the first claim, and when too many days were
## missed.
func streak() -> int:
	return _status().streak


## Today's reward before the claim, tomorrow's after it. It is what the pack promises: a full store
## takes less. Empty when the pack gives nothing that day, or has no daily rewards.
func next_reward() -> FourXReward:
	return _status().next_reward


## The VIP points that come with [method next_reward], or 0.
func next_vip_points() -> int:
	return _status().next_vip_points


## Claims today's reward. [member FourXClaim.reward] and [member FourXClaim.vip_points] are what the
## player got. [member FourXClient.vip] has the points a moment later. When the result comes,
## this part and the base are up to date. Only if the connection fails right after the claim ran,
## its result comes half a minute later without that.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]ALREADY_SIGNED_IN[/code]: today's reward was claimed before.
## [br]- [code]SIGN_IN_DISABLED[/code]: the server's pack has no daily rewards.
func claim() -> FourXClaim:
	return await _keeper.claim(PATH)


func _status() -> DailyRewardStatus:
	var known: DailyRewardStatus = _kept.ask()
	return known if known else DailyRewardStatus.new()


func _to_status(answer: JsonRecord, at_ms: int) -> DailyRewardStatus:
	return DailyRewardStatus.of(answer, at_ms, _pack.day_starts_at_hour)
