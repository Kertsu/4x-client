class_name FourXVip
extends FourXPart
## The VIP ladder that a player climbs for good. It is [member FourXClient.vip].
##
## Points come from purchases, from items and from the daily reward. The server counts them, and the
## client reads them a moment after such an order, also while nobody asks. Each level can give the
## base more, such as another queue, and what the client says about orders has that already. It can
## also give a reward every day, which waits until the player claims it. A day that was missed is
## gone. A new day starts like that of [FourXDailyReward].
##
## The server's level counts. After an update its ladder can be another one than that of the game's
## pack. Then the numbers here still fit together, see [method points_for].

## The player reached a higher level. It comes once, after [signal FourXPart.changed] and after the
## result of the order that brought it, with the last level when one order skipped some. While
## [method claim] is under way too, it can come before the result of a purchase or of the daily
## reward. When the answer to that order got lost, it comes as soon as the client can read again. A
## level that the player has already when the client reads it for the first time after
## [method FourXClient.sign_in] isn't told, such as one from another phone.
## [constant FourXReport.VIP_LEVEL] is for those.
signal level_reached(level: int)

const Pack := preload("../pack/pack.gd")
const VipLadder := preload("../pack/vip_ladder.gd")
const VipStanding := preload("vip_standing.gd")
const VipStatus := preload("vip_status.gd")

var _pack: Pack
var _ladder: VipLadder:
	get:
		return _pack.vip
var _standing: VipStanding


func _init(keeper: PartKeeper, pack: Pack, standing: VipStanding) -> void:
	super(keeper)
	_pack = pack
	_standing = standing
	_standing.level_reached.connect(level_reached.emit)


## The player's level. Everybody starts at 0.
func level() -> int:
	return _standing.level()


## All points collected so far. They never go down, and go on after the last level.
func points() -> int:
	var status := _standing.find_status()
	return status.points if status else 0


## The points needed in all for a level. 0 for level 0, and for one that isn't there.
##
## So the way from this level to the next goes from [code]points_for(level())[/code] to
## [code]points_for(level() + 1)[/code], and [method points] is always in between. At
## [method last_level] there is no next one.
func points_for(level_number: int) -> int:
	if level_number <= 0 or level_number > last_level():
		return 0

	var by_pack := _ladder.levels[mini(level_number, _ladder.last_level())].points
	var status := _standing.find_status()
	if not status:
		return by_pack
	if level_number <= status.level:
		return mini(by_pack, status.points)
	if level_number == status.level + 1:
		return status.next_level_points
	return maxi(by_pack, status.next_level_points)


## What the player's level gives every day, whether or not today's was claimed. It is what the
## game's pack promises: a full store takes less. Null when the level gives nothing, and until
## [method FourXPart.is_known]. It is also null when only the server's pack has a reward for this
## level, before the game has the update.
func daily_reward() -> FourXReward:
	var status := _standing.find_status()
	return _ladder.daily_reward_at(status.level) if status else null


## Whether today's [method daily_reward] can be claimed. False when there is none. Once a day was
## claimed, another level gives nothing more until the next one.
##
## It goes by the game's pack. If that has a reward for this level and the server's has none, this
## stays true, and [method claim] is refused with [code]NO_VIP_DAILY_REWARD[/code].
func is_waiting() -> bool:
	return daily_reward() != null and not _standing.is_daily_claimed()


## What a level gives, with the reward for every day. Level 0 can give something too. Null for a
## level that the game's pack doesn't have.
##
## It goes by the game's pack, also before the player is signed in. After an update the server can
## have another ladder, so a level up to [method last_level] can be null here.
func what_level_gives(level_number: int) -> FourXVipBonus:
	return _ladder.find_bonus(level_number)


## Claims today's reward of the level that the player has when the server decides. That can be
## another one than was just shown, when an order that gives points is still under way.
##
## The result doesn't say what the base got, because the server doesn't. The report of the kind
## [constant FourXReport.VIP_DAILY_REWARD] has it, a moment later. When the result comes, this part
## and the base are up to date. Only if the connection fails right after the claim ran, its result
## comes half a minute later without that.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]ALREADY_CLAIMED[/code]: today's reward was claimed before, also on another level.
## [br]- [code]NO_VIP_DAILY_REWARD[/code]: the level gives none, or the server's pack has no VIP.
func claim() -> FourXResult:
	var answer := await _keeper.give_order("%s/daily" % VipStanding.PATH)
	if answer.is_ok():
		return FourXResult.success()

	return FourXResult.refusal(answer.code(), answer.message())


## The highest level there is. 0 for a game without VIP.
func last_level() -> int:
	var status := _standing.find_status()
	if not status:
		return _ladder.last_level()
	if status.next_level_points == VipStatus.NO_NEXT_LEVEL:
		return status.level
	return maxi(status.level + 1, _ladder.last_level())
