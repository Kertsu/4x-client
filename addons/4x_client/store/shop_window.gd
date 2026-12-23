extends RefCounted
## Every offer as it is now. A store can have hundreds, and a screen asks for them some times a
## second, so they are only worked out again when something about them can be different.

const BaseState := preload("../base/base_state.gd")
const OfferList := preload("offer_list.gd")
const OfferTerms := preload("offer_terms.gd")
const Pack := preload("../pack/pack.gd")
const StoreRules := preload("store_rules.gd")

var _pack: Pack
var _offers: Dictionary[String, FourXOffer] = {}

## What `_offers` was worked out from. Both are new objects when anything in them is.
var _list: OfferList
var _base: BaseState
## The next moment at which an offer or a level changes by itself.
var _holds_until_ms := 0


func _init(pack: Pack) -> void:
	_pack = pack


## By id, in the order of `list`. The time only goes back together with a new `base`, because both
## come with the same answer.
func offers_at(list: OfferList, base: BaseState, now_ms: int) -> Dictionary[String, FourXOffer]:
	if list == _list and base == _base and now_ms < _holds_until_ms:
		return _offers

	_offers = {}
	_list = list
	_base = base
	_holds_until_ms = base.next_job_end_after(now_ms)
	for terms: OfferTerms in list.offers.values():
		var offer := StoreRules.offer_at(_pack, base, terms, now_ms)
		_offers[offer.id] = offer
		for moment_ms: int in [offer.begins_ms, offer.ends_ms, offer.resets_ms]:
			if moment_ms > now_ms:
				_holds_until_ms = mini(_holds_until_ms, moment_ms)
	return _offers
