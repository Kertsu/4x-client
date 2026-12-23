extends GutTest
## Offers are worked out again when something can be different, and not before.

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const OfferList := preload("res://addons/4x_client/store/offer_list.gd")
const OfferViews := preload("res://tests/support/offer_views.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const ShopWindow := preload("res://addons/4x_client/store/shop_window.gd")

const NOW_MS := BaseViews.AS_OF_MS

var window: ShopWindow


func before_each() -> void:
	window = ShopWindow.new(Pack.new(PackInMemory.new({"resources": [], "buildings": []})))


func test_keeps_the_offers_until_something_changes() -> void:
	var list := _list({})
	var base := BaseViews.state({})
	var first := _find(list, base, 0)
	assert_eq(_find(list, base, 1_000_000), first)

	assert_ne(_find(_list({}), base, 1_000_000), first)
	first = _find(list, base, 1_000_000)
	assert_ne(_find(list, BaseViews.state({}), 1_000_000), first)


func test_changes_at_every_moment_of_an_offer() -> void:
	var list := _list(
		{
			"availableFrom": IsoTime.from_unix_ms(NOW_MS + 1000),
			"availableUntil": IsoTime.from_unix_ms(NOW_MS + 3000),
			"limit": 2,
			"purchased": 2,
			"limitResets": "daily",
			"limitResetsAt": IsoTime.from_unix_ms(NOW_MS + 2000),
		}
	)
	var base := BaseViews.state({})
	var seen: Array = []
	for later_ms: int in [0, 999, 1000, 1999, 2000, 2999, 3000]:
		var offer := _find(list, base, later_ms)
		seen.append([offer.is_on_sale, offer.remaining])

	assert_eq(
		seen, [[false, 0], [false, 0], [true, 0], [true, 0], [true, 2], [true, 2], [false, 2]]
	)


func test_changes_when_a_job_ends() -> void:
	var list := _list({"requires": {"levels": [{"buildingId": "hall", "level": 2}]}})
	var base := BaseViews.state({"buildQueue": [BaseViews.build("b1", "hall", 2, 60)]})
	assert_eq(_find(list, base, 0).locked_by.size(), 1)
	assert_eq(_find(list, base, 59_999).locked_by.size(), 1)
	assert_eq(_find(list, base, 60_000).locked_by.size(), 0)


func test_changes_with_the_vip_level() -> void:
	var list := _list({"requires": {"vipLevel": 2}, "locked": true})
	var base := BaseViews.state({})
	var seen: Array = []
	for vip_level: int in [0, 1, 2]:
		seen.append(window.offers_at(list, base, NOW_MS, vip_level)["deal"].locked_by.size())

	assert_eq(seen, [1, 1, 0])


func _find(list: OfferList, base: BaseState, later_ms: int) -> FourXOffer:
	return window.offers_at(list, base, NOW_MS + later_ms)["deal"]


func _list(changes: Dictionary) -> OfferList:
	var answer := {"offers": [OfferViews.offer("deal", changes)]}
	return OfferList.of(JsonRecord.of(answer, "", []), NOW_MS)
