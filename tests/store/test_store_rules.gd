extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const OfferTerms := preload("res://addons/4x_client/store/offer_terms.gd")
const OfferViews := preload("res://tests/support/offer_views.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const StoreRules := preload("res://addons/4x_client/store/store_rules.gd")

const NOW_MS := BaseViews.AS_OF_MS
const HALL := {"buildingId": "hall", "level": 2}
const ARCHERY := {"researchId": "archery", "level": 1}

var pack: Pack
var base: BaseState


func before_each() -> void:
	# The pack of a game that knows a resource the base has never got any of.
	var tokens := {"id": "tokens", "premium": true}
	pack = Pack.new(PackInMemory.new({"resources": [tokens], "buildings": []}))
	base = _base_with({})


func test_nothing_is_missing_for_what_can_be_bought() -> void:
	assert_eq(_reasons({}), [])
	assert_eq(_reasons({"currency": "medal", "price": 2}), [])
	assert_eq(_reasons({"limit": 3, "purchased": 2}), [])


func test_the_base_has_to_pay() -> void:
	var missing := _missing({"price": 11})
	assert_eq(missing.size(), 1)
	assert_eq(missing[0].reason, "INSUFFICIENT_RESOURCES")
	assert_eq([missing[0].id, missing[0].needed, missing[0].available], ["gems", 11, 10])

	missing = _missing({"currency": "medal", "price": 3})
	assert_eq(missing[0].reason, "INSUFFICIENT_ITEMS")
	assert_eq([missing[0].id, missing[0].needed, missing[0].available], ["medal", 3, 2])


func test_what_comes_in_can_pay() -> void:
	assert_eq(_reasons({"currency": "food", "price": 1}), ["INSUFFICIENT_RESOURCES"])
	assert_eq(_reasons({"currency": "food", "price": 1}, 1000), [])


func test_knows_a_new_resource_by_the_pack_of_the_game() -> void:
	assert_eq(_reasons({"currency": "tokens"}), ["INSUFFICIENT_RESOURCES"])
	assert_eq(_offer({"currency": "tokens"}).cost.resources, {"tokens": 5})
	assert_eq(_offer({"currency": "tokens"}).cost.items, {})


func test_a_sold_out_offer_has_none_left() -> void:
	var sold_out := {"limit": 3, "purchased": 3}
	var missing := _missing(sold_out)
	assert_eq(missing.size(), 1)
	assert_eq(missing[0].reason, "PURCHASE_LIMIT_REACHED")
	assert_eq(missing[0].id, "deal")
	assert_eq(_offer(sold_out).remaining, 0)

	# The limit can get lower in an update.
	assert_eq(_offer({"limit": 1, "purchased": 3}).remaining, 0)


func test_the_end_of_an_offer_is_not_part_of_it() -> void:
	var minute := {
		"availableFrom": IsoTime.from_unix_ms(NOW_MS),
		"availableUntil": IsoTime.from_unix_ms(NOW_MS + 60_000),
	}

	assert_eq(_reasons(minute, -1), ["OFFER_UNAVAILABLE"])
	assert_eq(_reasons(minute, 0), [])
	assert_eq(_reasons(minute, 59_999), [])
	assert_eq(_reasons(minute, 60_000), ["OFFER_UNAVAILABLE"])


## The server's `locked` is from before the level was reached, or from before it was known here.
func test_levels_go_by_what_the_base_has_now() -> void:
	var asks_for_hall := {"requires": {"levels": [HALL]}, "locked": true}
	base = _base_with({"buildQueue": [BaseViews.build("b1", "hall", 2, 60)]})
	assert_eq(_reasons(asks_for_hall, 59_999), ["OFFER_LOCKED"])
	assert_eq(_reasons(asks_for_hall, 60_000), [])
	assert_eq(_offer(asks_for_hall, 60_000).locked_by, [])

	assert_eq(_reasons({"requires": {"levels": [HALL]}, "locked": false}), ["OFFER_LOCKED"])


func test_every_level_that_is_missing_is_named() -> void:
	var missing := _missing({"requires": {"levels": [HALL, {"anyOf": [HALL, ARCHERY]}]}})

	assert_eq(missing.size(), 2)
	assert_eq(missing[0].any_of[0].id, "hall")
	assert_eq(missing[1].any_of.size(), 2)


func test_a_vip_level_is_missing_for_as_long_as_the_server_says_so() -> void:
	var asked := {"requires": {"levels": [HALL], "vipLevel": 3}}
	var missing := _missing(asked.merged({"locked": true}))
	assert_eq(missing.size(), 2)
	assert_eq([missing[1].reason, missing[1].needed, missing[1].any_of], ["OFFER_LOCKED", 3, []])

	base = _base_with({"buildings": {"hall": [2]}})
	assert_eq(_reasons(asked.merged({"locked": true})), ["OFFER_LOCKED"])
	assert_eq(_reasons(asked.merged({"locked": false})), [])


func test_lists_everything_that_is_missing_at_once() -> void:
	var over := {"availableUntil": IsoTime.from_unix_ms(NOW_MS)}
	var hopeless := {
		"price": 99,
		"limit": 1,
		"purchased": 1,
		"requires": {"levels": [HALL], "vipLevel": 1},
		"locked": true,
	}

	assert_eq(
		_reasons(hopeless.merged(over)),
		[
			"OFFER_UNAVAILABLE",
			"OFFER_LOCKED",
			"OFFER_LOCKED",
			"PURCHASE_LIMIT_REACHED",
			"INSUFFICIENT_RESOURCES",
		]
	)


func _base_with(fields: Dictionary) -> BaseState:
	var own := {
		"resources":
		{"gems": BaseViews.resource(10, null, 0), "food": BaseViews.resource(0, 100, 3600)},
		"items": {"medal": 2},
	}
	return BaseViews.state(fields.merged(own))


func _terms(changes: Dictionary) -> OfferTerms:
	return OfferTerms.new(JsonRecord.of(OfferViews.offer("deal", changes), "", []))


func _offer(changes: Dictionary, later_ms: int = 0) -> FourXOffer:
	return StoreRules.offer_at(pack, base, _terms(changes), NOW_MS + later_ms)


func _missing(changes: Dictionary, later_ms: int = 0) -> Array[FourXMissing]:
	return StoreRules.missing(base, _offer(changes, later_ms), NOW_MS + later_ms)


func _reasons(changes: Dictionary, later_ms: int = 0) -> Array[String]:
	var reasons: Array[String] = []
	for entry: FourXMissing in _missing(changes, later_ms):
		reasons.append(entry.reason)
	return reasons
