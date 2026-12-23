class_name FourXVip
extends FourXPart
## The VIP ladder that a player climbs for good. It is [member FourXClient.vip].
##
## Points come from purchases, from items and from the daily reward. The server counts them, and the
## client reads them a moment after such an order, also while nobody asks. Each level can give the
## base more, such as another queue, and what the client says about orders has that already.
##
## The server's level counts. After an update its ladder can be another one than that of the game's
## pack. Then the numbers here still fit together, see [method points_for].

## The player reached a higher level. It comes once, after [signal FourXPart.changed] and after the
## result of the order that brought it, with the last level when one order skipped some. When the
## answer to that order got lost, it comes as soon as the client can read again. A level that the
## player has already when the client reads it for the first time after [method FourXClient.sign_in]
## isn't told, such as one from another phone. [constant FourXReport.VIP_LEVEL] is for those.
signal level_reached(level: int)

const Pack := preload("../pack/pack.gd")
const VipLadder := preload("../pack/vip_ladder.gd")
const VipStanding := preload("vip_standing.gd")
const VipStatus := preload("vip_status.gd")

var _ladder: VipLadder
var _standing: VipStanding


func _init(keeper: PartKeeper, pack: Pack, standing: VipStanding) -> void:
	super(keeper)
	_ladder = pack.vip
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


## The highest level there is. 0 for a game without VIP.
func last_level() -> int:
	var status := _standing.find_status()
	if not status:
		return _ladder.last_level()
	if status.next_level_points == VipStatus.NO_NEXT_LEVEL:
		return status.level
	return maxi(status.level + 1, _ladder.last_level())
