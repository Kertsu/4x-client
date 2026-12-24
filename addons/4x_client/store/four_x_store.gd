class_name FourXStore
extends FourXPart
## What the player can buy for resources and items. It is [member FourXClient.store].
##
## The server says what is on sale, what that costs and how many were bought. What follows from that
## by the clock and by what the base has now is worked out here, when you ask. So an offer begins,
## ends, opens and starts over at the right moment, also without a connection.

const KeptAnswer := preload("../part/kept_answer.gd")
const OfferList := preload("offer_list.gd")
const Pack := preload("../pack/pack.gd")
const ShopWindow := preload("shop_window.gd")
const StoreRules := preload("store_rules.gd")
const VipStanding := preload("../vip/vip_standing.gd")

const PATH := "store"

var _kept: KeptAnswer
var _window: ShopWindow
var _vip: VipStanding
## By offer.
var _under_way: Dictionary[String, Purchase] = {}


## A purchase that isn't decided yet.
class Purchase:
	extends RefCounted
	signal ended(result: FourXResult)


func _init(keeper: PartKeeper, pack: Pack, vip: VipStanding) -> void:
	super(keeper)
	_vip = vip
	# A level can open an offer, and as long as the VIP level isn't known, only the server says so.
	keeper.follows_base = true
	_window = ShopWindow.new(pack)
	_kept = keeper.keep(PATH, OfferList.of)


## Every offer in the pack's order, also one that can't be bought now. Empty for a pack without a
## store. The server's pack counts, so after an update there can be one that the game has no words
## for yet.
func offers() -> Array[FourXOffer]:
	var found: Array[FourXOffer] = []
	var list: OfferList = _kept.ask()
	if list:
		found.assign(_offers_in(list).values())
	return found


## Everything that buying an offer still needs, so that a screen can show it at once. Empty when it
## can be bought. The first entry has the reason the server would give. Before the server has said
## what is on sale, that is [constant FourXResult.NO_ANSWER].
func missing_for(offer_id: String) -> Array[FourXMissing]:
	var base := _keeper.find_base()
	if not base:
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]
	var list: OfferList = _kept.ask()
	if not list:
		return [FourXMissing.new(FourXResult.NO_ANSWER)]
	var offer: FourXOffer = _offers_in(list).get(offer_id)
	if not offer:
		return [FourXMissing.new("UNKNOWN_OFFER", offer_id)]

	return StoreRules.missing(base, offer, _keeper.now_ms())


## Seconds until a moment of an offer, such as [member FourXOffer.ends_ms]: 0 when it is over, and
## [constant @GDScript.INF] when it never comes. It doesn't depend on the phone's clock.
func time_until(moment_ms: int) -> float:
	return _keeper.seconds_until(moment_ms)


## Buys one of an offer. What the storage has no room for is lost. When the result comes, this part
## and the base are up to date. Only if the connection fails right after the purchase ran, its
## result comes half a minute later without that.
##
## While a purchase of the same offer is under way, another call buys nothing more and gives the
## result of that one. A call after the result is another purchase, so a button that a player may
## tap twice has to wait a moment longer.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]UNKNOWN_OFFER[/code]: the server's pack has no such offer.
## [br]- [code]OFFER_UNAVAILABLE[/code]: it isn't on sale now, or was taken out.
## [br]- [code]OFFER_LOCKED[/code]: something has to be reached first.
## [br]- [code]PURCHASE_LIMIT_REACHED[/code]: the player has bought as many as they may for now.
## [br]- [code]INSUFFICIENT_RESOURCES[/code], [code]INSUFFICIENT_ITEMS[/code]: the base can't pay.
##
## In the first moments after an offer began, its limit started over or a level opened it, a server
## whose clock is a little behind can still refuse with [code]OFFER_UNAVAILABLE[/code],
## [code]PURCHASE_LIMIT_REACHED[/code] or [code]OFFER_LOCKED[/code], although nothing was missing.
## Nothing is spent then. The offer shows as closed again, and opens a moment later.
func buy(offer_id: String) -> FourXResult:
	if offer_id in _under_way:
		return await _under_way[offer_id].ended

	var purchase := Purchase.new()
	_under_way[offer_id] = purchase
	var answer := await _keeper.give_order("%s/%s/purchase" % [PATH, offer_id.uri_encode()])
	_under_way.erase(offer_id)

	var result := FourXResult.success()
	if not answer.is_ok():
		result = FourXResult.refusal(answer.code(), answer.message())
	purchase.ended.emit(result)
	return result


## By id, as they are now.
func _offers_in(list: OfferList) -> Dictionary[String, FourXOffer]:
	return _window.offers_at(list, _keeper.find_base(), _keeper.now_ms(), _vip.level())
