extends "../part/part_state.gd"
## All offers as one answer of the server describes them. It has everything about them, so what the
## game's own pack says about its store doesn't matter, and the two can differ after an update.

const JsonRecord := preload("../shared/json_record.gd")
const OfferList := preload("offer_list.gd")
const OfferTerms := preload("offer_terms.gd")

## A server whose clock is a little behind can still show a count that has started over. It is asked
## again after this time.
const BEHIND_MS := 5_000

## Nothing tells when the server gets other prices or offers, so a screen that stays open asks again
## after this time.
const LONGEST_MS := 300_000

## By id, in the order of the server's pack.
var offers: Dictionary[String, OfferTerms] = {}


## `at_ms` is when the server said so. It holds until the first limit starts over, or for
## `LONGEST_MS`.
static func of(answer: JsonRecord, at_ms: int) -> OfferList:
	var list := OfferList.new()
	list.old_from_ms = at_ms + LONGEST_MS
	for entry: JsonRecord in answer.records("offers"):
		var offer := OfferTerms.new(entry)
		list.offers[offer.id] = offer
		list.old_from_ms = mini(list.old_from_ms, offer.resets_ms)

	if list.old_from_ms <= at_ms:
		list.old_from_ms = at_ms + BEHIND_MS
	return list
