extends GutTest

const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const OfferDefinition := preload("res://addons/4x_client/pack/offer_definition.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const PLAIN := {"id": "deal", "currency": "gems", "price": 5, "reward": {"items": {"key": 1}}}


func test_a_plain_offer_has_no_limit_and_is_always_on_sale() -> void:
	var offer := _offers([PLAIN])[0]

	assert_eq([offer.id, offer.currency, offer.price], ["deal", "gems", 5])
	assert_eq(offer.reward.items, {"key": 1})
	assert_eq(
		[offer.limit, offer.limit_resets], [OfferDefinition.NO_LIMIT, OfferDefinition.FOR_GOOD]
	)
	assert_eq([offer.requires, offer.vip_level], [[], 0])
	assert_eq([offer.begins_ms, offer.ends_ms], [0, OfferDefinition.NEVER_MS])


func test_reads_everything_an_offer_can_say() -> void:
	var details := {
		"limit": 3,
		"limitResets": "monthly",
		"requires": {"levels": [{"buildingId": "hall", "level": 2}], "vipLevel": 1},
		"availableFrom": "2026-01-03T00:00:00Z",
		"availableUntil": "2026-01-05T02:00:00.5+02:00",
	}
	var offer := _offers([PLAIN.merged(details)])[0]

	assert_eq([offer.limit, offer.limit_resets, offer.vip_level], [3, "monthly", 1])
	assert_eq(offer.requires[0].any_of[0].level, 2)
	assert_eq(IsoTime.from_unix_ms(offer.begins_ms), "2026-01-03T00:00:00.000Z")
	assert_eq(IsoTime.from_unix_ms(offer.ends_ms), "2026-01-05T00:00:00.500Z")


func test_a_pack_without_a_store_has_no_offers() -> void:
	assert_eq(OfferDefinition.all_in(PackInMemory.new({}), []), [])


func test_says_what_it_can_not_read() -> void:
	var problems: Array[String] = []
	var broken := PLAIN.merged({"price": "much", "availableFrom": "soon"}, true)
	OfferDefinition.all_in(PackInMemory.new({"store": [broken]}), problems)

	assert_eq(
		problems, ["store[0].price should be a number", "store[0].availableFrom should be a moment"]
	)


func _offers(entries: Array) -> Array[OfferDefinition]:
	var problems: Array[String] = []
	var offers := OfferDefinition.all_in(PackInMemory.new({"store": entries}), problems)
	assert_eq(problems, [])
	return offers
