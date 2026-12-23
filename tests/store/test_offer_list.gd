extends GutTest
## What the client makes of the engine's answer about the store, and how it goes on by the clock.

const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const OfferList := preload("res://addons/4x_client/store/offer_list.gd")
const OfferTerms := preload("res://addons/4x_client/store/offer_terms.gd")
const OfferViews := preload("res://tests/support/offer_views.gd")

const NOW := "2026-03-03T12:00:00.000Z"
const TONIGHT := "2026-03-04T04:00:00.000Z"


func test_an_offer_without_anything_special() -> void:
	var plain := _terms({})

	assert_eq([plain.id, plain.currency, plain.price], ["deal", "gems", 5])
	assert_eq(plain.reward.items, {"key": 1})
	assert_eq([plain.limit, plain.reset], [FourXOffer.UNLIMITED, FourXOffer.NEVER])
	assert_eq([plain.requires, plain.vip_level, plain.was_locked], [[], 0, false])
	assert_eq([plain.begins_ms, plain.ends_ms], [0, OfferTerms.NEVER_MS])


func test_a_count_starts_over_again_and_again() -> void:
	var tonight := _ms(TONIGHT)
	var day := 24 * 3_600_000
	var daily := _terms({"limit": 3, "purchased": 2}.merged(OfferViews.resets("daily", TONIGHT)))
	assert_eq([daily.purchased_at(tonight - 1), daily.resets_ms_at(tonight - 1)], [2, tonight])
	assert_eq([daily.purchased_at(tonight), daily.resets_ms_at(tonight)], [0, tonight + day])
	assert_eq(daily.resets_ms_at(tonight + 10 * day - 1), tonight + 10 * day)

	var weekly := _terms({"limit": 3}.merged(OfferViews.resets("weekly", TONIGHT)))
	assert_eq(weekly.resets_ms_at(tonight + 8 * day), tonight + 14 * day)

	var first := "2026-04-01T04:00:00.000Z"
	var monthly := _terms({"limit": 3}.merged(OfferViews.resets("monthly", first)))
	assert_eq(monthly.resets_ms_at(_ms(first)), _ms("2026-05-01T04:00:00.000Z"))
	assert_eq(
		monthly.resets_ms_at(_ms("2027-02-01T03:59:59.999Z")), _ms("2027-02-01T04:00:00.000Z")
	)


func test_a_count_for_good_never_starts_over() -> void:
	var once := _terms({"limit": 1, "purchased": 1})

	assert_eq(once.purchased_at(_ms("2099-01-01T00:00:00.000Z")), 1)
	assert_eq(once.resets_ms_at(_ms(NOW)), OfferTerms.NEVER_MS)


func test_holds_until_the_first_count_starts_over() -> void:
	var weekly := OfferViews.offer("week", OfferViews.resets("weekly", "2026-03-09T04:00:00.000Z"))
	var daily := OfferViews.offer("day", OfferViews.resets("daily", TONIGHT))

	assert_eq(_list([weekly, daily], "2026-03-04T03:59:00.000Z").old_from_ms, _ms(TONIGHT))
	assert_eq(_list([weekly, daily]).offers.keys(), ["week", "day"])


## Prices can change without a word.
func test_never_holds_for_long() -> void:
	var daily := OfferViews.offer("day", OfferViews.resets("daily", TONIGHT))

	for offers: Array in [[], [OfferViews.offer("plain")], [daily]]:
		assert_eq(_list(offers).old_from_ms, _ms(NOW) + OfferList.LONGEST_MS)


## The client's day has begun, and the server that answers isn't there yet.
func test_an_answer_about_a_day_that_is_over_is_soon_old() -> void:
	var daily := OfferViews.offer("day", OfferViews.resets("daily", TONIGHT))

	assert_eq(_list([daily], TONIGHT).old_from_ms, _ms(TONIGHT) + OfferList.BEHIND_MS)


func _terms(changes: Dictionary) -> OfferTerms:
	return _list([OfferViews.offer("deal", changes)]).offers["deal"]


func _list(offers: Array, at: String = NOW) -> OfferList:
	var problems: Array[String] = []
	var list := OfferList.of(JsonRecord.of({"offers": offers}, "", problems), _ms(at))
	assert_eq(problems, [])
	return list


func _ms(moment: String) -> int:
	return IsoTime.to_unix_ms(moment)
