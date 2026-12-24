class_name FourXPrizes
extends FourXPart
## What the player has won and not collected yet, such as for a place in the ranking of an event. It
## is [member FourXClient.prizes].
##
## The server never pays a prize by itself, so that the player can make room in the stores first. A
## prize can have an end. After that it is gone, and nothing of it was paid.
##
## Nothing tells when a prize was won. While somebody asks, this part reads the prizes again every
## half minute, and as soon as the base says that their number has changed. A game that never asks
## for them sends nothing. So for a badge on the main screen, ask [method waiting] there, a few
## times a second like everything else.

const BaseState := preload("../base/base_state.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const PrizeList := preload("prize_list.gd")

const PATH := "prizes"

var _kept: KeptAnswer
## The last base whose number of prizes was held against the list.
var _compared: BaseState
## The base that was in hand when the list came in. Until there is another, the list is newer.
var _base_before_list: BaseState
var _listed_ms: int


func _init(keeper: PartKeeper) -> void:
	super(keeper)
	_kept = keeper.keep(PATH, PrizeList.of)
	# A prize stays as it was won, whatever the pack says now.
	_kept.follows_pack = false
	_kept.taken.connect(_note_base)
	keeper.base_changed.connect(_compare_with_base)


## What can be claimed now, the newest first. These are 50 at most. When there are more, the next
## ones come in as soon as one of these is claimed or gone.
func all() -> Array[FourXPrize]:
	var found: Array[FourXPrize] = []
	var list: PrizeList = _kept.ask()
	if not list:
		return found

	var base := _keeper.find_base()
	var now_ms := _keeper.now_ms()
	var told_ms := _listed_ms if base == _base_before_list else FourXPrize.NEVER_MS
	for prize: FourXPrize in list.prizes_at(now_ms):
		found.append(prize.seen_by(base, now_ms, told_ms))
	return found


## How many can be claimed now, for a badge, also when that is more than [method all] has. It goes
## down by itself when the time of one is over.
func waiting() -> int:
	var list: PrizeList = _kept.ask()
	return list.count_at(_keeper.now_ms()) if list else 0


## Seconds until [param prize] is gone: 0 when it is, and [constant @GDScript.INF] when it waits for
## good. It doesn't depend on the phone's clock.
func time_to_claim(prize: FourXPrize) -> float:
	return _keeper.seconds_until(prize.expires_ms)


## Collects the prize with this [member FourXPrize.id]. [member FourXClaim.reward] is what the base
## got. What the stores have no room for is lost for good, so show [member FourXPrize.overflow]
## before. When the result comes, the prizes and the base are up to date. Only if the connection
## fails right after the claim ran, its result comes half a minute later without that.
##
## A prize is paid once, however often this is called. Claim one prize after the other: until the
## result comes, nobody knows how much room is left for the next one.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]PRIZE_ALREADY_CLAIMED[/code]: the player has it already, for example from another
## phone.
## [br]- [code]UNKNOWN_PRIZE[/code]: the player has no such prize, or its time is over. That can
## come in the last moment, when the server's clock is a little ahead.
## [br]- [code]BAD_REQUEST[/code]: this is no id of a prize.
func claim(prize_id: String) -> FourXClaim:
	return await _keeper.claim("%s/%s/claim" % [PATH, prize_id.uri_encode()])


func _note_base(_newer: PrizeList) -> void:
	_base_before_list = _keeper.find_base()
	_listed_ms = _keeper.now_ms()


## The base has only the number of prizes. It comes with every order and every other read of the
## base, so a list that doesn't fit it is old. The same base is told of again when a job in it ends,
## and may be older than the list by then.
func _compare_with_base() -> void:
	var base := _keeper.find_base()
	if base == _compared:
		return

	_compared = base
	var list: PrizeList = _kept.find_state()
	if list and base.unclaimed_prizes != list.count_at(base.as_of_ms):
		_kept.outdate()
