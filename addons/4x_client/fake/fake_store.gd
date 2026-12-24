extends RefCounted
## What the fake server sells, by the engine's rules.

const BaseState := preload("../base/base_state.gd")
const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const FakeQuests := preload("fake_quests.gd")
const FakeVip := preload("fake_vip.gd")
const GamePeriod := preload("../time/game_period.gd")
const IsoTime := preload("../shared/iso_time.gd")
const OfferDefinition := preload("../pack/offer_definition.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
const PackSource := preload("../pack/pack_source.gd")
const Requirement := preload("../pack/requirement.gd")

const NEVER_MS := OfferDefinition.NEVER_MS

var _pack: Pack
## In the pack's order.
var _offers: Dictionary[String, OfferDefinition] = {}


## How often a base bought an offer until its limit starts over. It never changes: the next purchase
## makes a new one. Once the limit has started over it counts for nothing, so no day, week or month
## in between has to be looked at.
class Purchases:
	extends RefCounted
	var count: int
	var ends_ms: int

	func _init(bought: int, starts_over_ms: int) -> void:
		count = bought
		ends_ms = starts_over_ms


## What can't be read is added to `problems`.
func _init(pack: Pack, source: PackSource, problems: Array[String]) -> void:
	_pack = pack
	for offer: OfferDefinition in OfferDefinition.all_in(source, problems):
		_offers[offer.id] = offer


## The engine's answer about the store for `base`, with the fields this client reads.
func to_view(base: FakeBase, now_ms: int) -> Dictionary:
	var state := base.to_state()
	var offers := []
	for offer: OfferDefinition in _offers.values():
		if not offer.is_retired:
			offers.append(_offer_to_view(base, state, offer, now_ms))
	return {"offers": offers}


## The engine's code for why an offer can't be bought, or an empty text.
func problem(base: FakeBase, offer_id: String, now_ms: int) -> String:
	if offer_id not in _offers:
		return "UNKNOWN_OFFER"

	var offer := _offers[offer_id]
	var state := base.to_state()
	if offer.is_retired or now_ms < offer.begins_ms or now_ms >= offer.ends_ms:
		return "OFFER_UNAVAILABLE"
	if _is_locked(base, state, offer, now_ms):
		return "OFFER_LOCKED"
	if offer.limit != OfferDefinition.NO_LIMIT:
		if _purchases_at(base, offer, now_ms).count >= offer.limit:
			return "PURCHASE_LIMIT_REACHED"

	var unpaid := OrderRules.unpaid(
		state, _price_in_resources(offer), _price_in_items(offer), 1, now_ms
	)
	return "" if unpaid.is_empty() else unpaid[0].reason


## Lets `base` pay for an offer, and gives it what is in it.
func sell(base: FakeBase, offer_id: String, now_ms: int) -> void:
	var offer := _offers[offer_id]
	base.pay(_price_in_resources(offer), _price_in_items(offer), 1)
	var credited := base.give(offer.reward)

	var before := _purchases_at(base, offer, now_ms)
	base.purchases[offer_id] = Purchases.new(before.count + 1, before.ends_ms)
	var details := {"offerId": offer_id, "currency": offer.currency, "price": offer.price}
	base.note(Fact.new("purchase.made", now_ms, details))
	base.reports.file_purchase(offer_id, now_ms, details.merged({"reward": credited}))
	var points := _pack.vip.points_for_purchase(offer.currency, offer.price)
	FakeVip.award(_pack, base, points, now_ms)


func set_purchases(base: FakeBase, offer_id: String, count: int, now_ms: int) -> void:
	base.purchases[offer_id] = Purchases.new(count, _end_ms(_offers[offer_id], now_ms))


func set_times(offer_id: String, begins_ms: int, ends_ms: int) -> void:
	_offers[offer_id].begins_ms = begins_ms
	_offers[offer_id].ends_ms = ends_ms


func _offer_to_view(
	base: FakeBase, state: BaseState, offer: OfferDefinition, now_ms: int
) -> Dictionary:
	var purchases := _purchases_at(base, offer, now_ms)
	var view := {
		"id": offer.id,
		"currency": offer.currency,
		"price": offer.price,
		"reward": {"resources": offer.reward.resources, "items": offer.reward.items},
		"limit": null,
		"limitResets": null,
		"limitResetsAt": _moment_to_view(purchases.ends_ms),
		"purchased": purchases.count,
		"requires": null,
		"locked": _is_locked(base, state, offer, now_ms),
		"availableFrom": _moment_to_view(offer.begins_ms),
		"availableUntil": _moment_to_view(offer.ends_ms),
	}
	if offer.limit != OfferDefinition.NO_LIMIT:
		view.limit = offer.limit
	if offer.limit_resets != OfferDefinition.FOR_GOOD:
		view.limitResets = offer.limit_resets
	if offer.vip_level > 0 or not offer.requires.is_empty():
		var levels := offer.requires.map(
			func(requirement: Requirement) -> Dictionary:
				return FakeQuests.requirement_to_view(requirement.any_of)
		)
		view.requires = {"levels": levels}
		if offer.vip_level > 0:
			view.requires["vipLevel"] = offer.vip_level
	return view


## Null for an offer that has always been on sale, always will be, or whose limit never starts over.
func _moment_to_view(moment_ms: int) -> Variant:
	if moment_ms in [0, NEVER_MS]:
		return null

	return IsoTime.from_unix_ms(moment_ms)


func _is_locked(base: FakeBase, state: BaseState, offer: OfferDefinition, now_ms: int) -> bool:
	return (
		offer.vip_level > base.vip_level()
		or not OrderRules.unmet(state, offer.requires, now_ms).is_empty()
	)


## What counts at `now_ms`. When another server's clock is ahead, that can be of the next day, and
## then that one counts here too.
func _purchases_at(base: FakeBase, offer: OfferDefinition, now_ms: int) -> Purchases:
	var ends_ms := _end_ms(offer, now_ms)
	var counted: Purchases = base.purchases.get(offer.id)
	return counted if counted and counted.ends_ms >= ends_ms else Purchases.new(0, ends_ms)


func _end_ms(offer: OfferDefinition, at_ms: int) -> int:
	return GamePeriod.end_ms(
		offer.limit_resets, at_ms, _pack.day_starts_at_hour, _pack.week_starts_on
	)


## Empty when it costs an item.
func _price_in_resources(offer: OfferDefinition) -> Dictionary[String, float]:
	if offer.currency not in _pack.resources:
		return {}

	return {offer.currency: float(offer.price)}


## Empty when it costs a resource.
func _price_in_items(offer: OfferDefinition) -> Dictionary[String, int]:
	if offer.currency in _pack.resources:
		return {}

	return {offer.currency: offer.price}
