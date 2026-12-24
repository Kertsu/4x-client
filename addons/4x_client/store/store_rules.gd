extends RefCounted
## What an offer is like at a moment and when it can be bought, as the engine's `purchaseOffer`
## decides it.

const BaseState := preload("../base/base_state.gd")
const OfferTerms := preload("offer_terms.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")


## `vip_level` is 0 as long as nobody knows it.
static func offer_at(
	pack: Pack, base: BaseState, terms: OfferTerms, now_ms: int, vip_level: int = 0
) -> FourXOffer:
	var offer := FourXOffer.new()
	offer.id = terms.id
	offer.cost = _cost(pack, base, terms)
	offer.reward = terms.reward
	offer.limit = terms.limit
	offer.remaining = terms.limit
	if terms.limit != FourXOffer.UNLIMITED:
		offer.remaining = maxi(0, terms.limit - terms.purchased_at(now_ms))
	offer.reset = terms.reset
	offer.resets_ms = terms.resets_ms_at(now_ms)
	offer.locked_by = _unmet(pack, base, terms, now_ms, vip_level)
	offer.is_on_sale = terms.begins_ms <= now_ms and now_ms < terms.ends_ms
	offer.begins_ms = terms.begins_ms
	offer.ends_ms = terms.ends_ms
	return offer


## Everything that is missing for `offer` as it is at `now_ms`. The first entry has the code the
## server would refuse it with.
static func missing(base: BaseState, offer: FourXOffer, now_ms: int) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if not offer.is_on_sale:
		entries.append(FourXMissing.new("OFFER_UNAVAILABLE", offer.id))
	entries.append_array(offer.locked_by)
	if offer.remaining == 0:
		entries.append(FourXMissing.new("PURCHASE_LIMIT_REACHED", offer.id))

	var price: Dictionary[String, float] = {}
	price.assign(offer.cost.resources)
	entries.append_array(OrderRules.unpaid(base, price, offer.cost.items, 1, now_ms))
	return entries


## The server only names what an offer costs. A base lists its resources, but not one that is new in
## the pack and that it never got any of. The game's pack may know that one.
static func _cost(pack: Pack, base: BaseState, terms: OfferTerms) -> FourXCost:
	if base.has_resource(terms.currency) or terms.currency in pack.resources:
		return FourXCost.new({terms.currency: float(terms.price)}, {}, 0)

	return FourXCost.new({}, {terms.currency: terms.price}, 0)


## Levels go by what the base has now. A VIP level is only missing when nothing says that the player
## has it: neither the level that is known, nor the server, which may have opened the offer since.
static func _unmet(
	pack: Pack, base: BaseState, terms: OfferTerms, now_ms: int, vip_level: int
) -> Array[FourXMissing]:
	var entries := OrderRules.unmet(base, terms.requires, now_ms)
	OrderRules.leave_out_retired(pack, base, entries, now_ms)
	for entry: FourXMissing in entries:
		entry.reason = "OFFER_LOCKED"
	if terms.vip_level > vip_level and terms.was_locked:
		entries.append(FourXMissing.new("OFFER_LOCKED", "", terms.vip_level))
	return entries
