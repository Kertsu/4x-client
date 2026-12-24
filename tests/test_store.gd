extends "support/client_test.gd"
## The store: asking, buying and listening, and being right at every moment something changes.

const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const SECONDS_PER_HOUR := 3600
const SECONDS_PER_DAY := 24 * SECONDS_PER_HOUR

## The tests start at midnight on Thursday, 1 January. The pack's day starts at 4.
const SECONDS_TO_NEXT_DAY := 4 * SECONDS_PER_HOUR
const START_MS := 1_767_225_600_000

var store: FourXStore
var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	store = client.store
	store.changed.connect(_note.bind("store"))
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_knows_nothing_until_the_server_has_answered() -> void:
	assert_false(store.is_known())
	assert_eq(store.offers(), [])
	assert_eq(_reasons("crate-deal"), [FourXResult.NO_ANSWER])

	clock.advance(0)
	assert_eq(news, ["store"])
	assert_eq(store.offers().size(), 8)
	assert_eq(_reasons("crate-deal"), [])


func test_says_what_an_offer_is_like() -> void:
	_look()
	var crate := _offer("crate-deal")
	assert_eq([crate.cost.resources, crate.cost.items], [{"gems": 1}, {}])
	assert_eq([crate.reward.resources, crate.reward.items], [{}, {"food-crate": 1}])
	assert_eq([crate.remaining, crate.limit, crate.reset], [2, 2, FourXOffer.DAILY])
	assert_eq(store.time_until(crate.resets_ms), float(SECONDS_TO_NEXT_DAY))
	assert_eq(store.time_until(crate.begins_ms), 0.0)
	assert_eq(store.time_until(crate.ends_ms), INF)
	assert_true(crate.is_on_sale)
	assert_eq(crate.locked_by, [])

	assert_eq(_offer("weekly-planks").reset, FourXOffer.WEEKLY)
	assert_eq(_offer("monthly-gems").reset, FourXOffer.MONTHLY)
	assert_eq(_offer("first-steps").reset, FourXOffer.NEVER)
	assert_eq(store.time_until(_offer("first-steps").resets_ms), INF)

	var trade := _offer("permit-trade")
	assert_eq([trade.cost.resources, trade.cost.items], [{}, {"permit": 1}])
	assert_eq([trade.limit, trade.remaining], [FourXOffer.UNLIMITED, FourXOffer.UNLIMITED])

	var night_sale := _offer("night-sale")
	assert_false(night_sale.is_on_sale)
	assert_eq(store.time_until(night_sale.begins_ms), float(SECONDS_PER_HOUR))
	assert_eq(store.time_until(night_sale.ends_ms), 2.5 * SECONDS_PER_HOUR + 0.5)


func test_says_what_has_to_be_reached_first() -> void:
	_look()
	var locked_by := _offer("builders-deal").locked_by
	assert_eq(reasons(locked_by), ["OFFER_LOCKED", "OFFER_LOCKED"])
	assert_eq(locked_by[0].any_of[0].id, "storehouse")
	assert_eq(locked_by[1].any_of.size(), 2)

	# Until the client knows VIP levels, the server's word counts.
	server.set_level("storehouse", 1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	locked_by = _offer("patron-deal").locked_by
	assert_eq([locked_by.size(), locked_by[0].any_of.size(), locked_by[0].needed], [1, 0, 1])
	assert_eq(_reasons("patron-deal"), ["OFFER_LOCKED"])


func test_what_a_game_does_with_the_list_changes_nothing() -> void:
	_look()
	var offers := store.offers()
	offers.clear()

	assert_eq(store.offers().size(), 8)


func test_sends_nothing_while_nobody_asks() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await client.upgrade("storehouse")
	clock.advance(40 * SECONDS_PER_DAY)

	assert_eq(_reads(), 0)


func test_asking_all_the_time_sends_one_request() -> void:
	_show_for(3 * SECONDS_PER_HOUR / 60.0)

	assert_eq(_reads(), 1)


func test_everything_is_up_to_date_when_a_purchase_gives_its_result() -> void:
	_look()
	line.sent.clear()
	line.seconds_back = 1
	_buy("crate-deal")
	clock.advance(2.9)
	assert_eq(results, [])
	clock.advance(0.1)

	assert_true(results[0].ok)
	assert_eq([client.amount_of("gems"), client.items_of("food-crate")], [4, 1])
	assert_eq(_offer("crate-deal").remaining, 1)
	assert_eq(line.sent[0].path.get_slice("/bases/", 1).get_slice("/", 1), "store")
	# Nobody waits for the VIP level, so it is read after that.
	assert_eq([line.sent.size(), line.sent_to("/vip")], [4, line.sent.slice(3)])


func test_a_double_tap_buys_once() -> void:
	server.answer_delay_seconds = 1
	_buy("crate-deal")
	_buy("crate-deal")
	_buy("permit-trade")
	clock.advance(0.5)
	_buy("crate-deal")
	clock.advance(20)

	assert_eq(line.sent_to("/crate-deal/purchase").size(), 1)
	assert_eq(results.size(), 4)
	assert_eq(results.filter(func(result: FourXResult) -> bool: return result.ok).size(), 3)
	assert_eq([client.amount_of("gems"), client.items_of("food-crate")], [4, 1])

	# Once it is over, the next tap is another purchase.
	_buy("crate-deal")
	clock.advance(20)
	assert_eq([client.amount_of("gems"), client.items_of("food-crate")], [3, 2])


func test_a_purchase_whose_answer_got_lost_runs_once() -> void:
	line.lost_answers = 1
	_buy("crate-deal")
	assert_eq(results, [])
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq([client.amount_of("gems"), client.items_of("food-crate")], [4, 1])
	assert_eq(_offer("crate-deal").remaining, 1)


## It says that nobody knows, and shows it once it does.
func test_a_purchase_without_any_answer_shows_once_the_connection_is_back() -> void:
	_look()
	line.lost_answers = 1
	_buy("crate-deal")
	line.is_cut = true
	_show_for(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(_offer("crate-deal").remaining, 2)
	line.is_cut = false
	_show_for(16)

	assert_eq(_offer("crate-deal").remaining, 1)
	assert_eq(client.items_of("food-crate"), 1)


func test_says_why_a_purchase_is_refused() -> void:
	assert_eq((await store.buy("wand/of ice")).reason, "UNKNOWN_OFFER")
	assert_eq((await store.buy("night-sale")).reason, "OFFER_UNAVAILABLE")
	assert_eq((await store.buy("builders-deal")).reason, "OFFER_LOCKED")
	assert_eq((await store.buy("permit-trade")).reason, "INSUFFICIENT_ITEMS")
	server.set_purchases("crate-deal", 2)
	assert_eq((await store.buy("crate-deal")).reason, "PURCHASE_LIMIT_REACHED")
	assert_eq(_reasons("crate-deal"), ["PURCHASE_LIMIT_REACHED"])
	assert_eq(_reasons("wand/of ice"), ["UNKNOWN_OFFER"])
	server.set_amount("gems", 0)
	assert_eq((await store.buy("first-steps")).reason, "INSUFFICIENT_RESOURCES")

	client.sign_out()
	assert_eq((await store.buy("crate-deal")).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(_reasons("crate-deal"), [FourXResult.NOT_SIGNED_IN])


func test_an_offer_begins_and_ends_without_a_word_from_the_server() -> void:
	_look()
	line.is_cut = true
	clock.advance(SECONDS_PER_HOUR - 0.001)
	assert_eq(_reasons("night-sale"), ["OFFER_UNAVAILABLE"])
	clock.advance(0.001)
	assert_eq(_reasons("night-sale"), [])
	assert_true(_offer("night-sale").is_on_sale)

	clock.advance(1.5 * SECONDS_PER_HOUR + 0.499)
	assert_true(_offer("night-sale").is_on_sale)
	clock.advance(0.001)
	assert_false(_offer("night-sale").is_on_sale)
	assert_eq(_reasons("night-sale"), ["OFFER_UNAVAILABLE"])


func test_a_count_starts_over_without_a_connection() -> void:
	server.set_purchases("crate-deal", 2)
	server.set_purchases("weekly-planks", 1)
	server.set_purchases("monthly-gems", 1)
	server.set_purchases("first-steps", 1)
	_look()
	line.is_cut = true
	clock.advance(SECONDS_TO_NEXT_DAY - 0.001)
	assert_eq(_remaining(), [0, 0, 0, 0])
	assert_eq(_reasons("crate-deal"), ["PURCHASE_LIMIT_REACHED"])
	clock.advance(0.001)
	assert_eq(_remaining(), [2, 0, 1, 0])
	assert_eq(_reasons("crate-deal"), [])
	assert_eq(store.time_until(_offer("crate-deal").resets_ms), float(SECONDS_PER_DAY))
	assert_eq(store.time_until(_offer("monthly-gems").resets_ms), 31.0 * SECONDS_PER_DAY)

	clock.advance(2 * SECONDS_PER_DAY)
	assert_eq(_remaining(), [2, 1, 1, 0])


func test_reads_again_when_a_count_has_started_over_and_somebody_asks() -> void:
	_look()
	clock.advance(SECONDS_TO_NEXT_DAY + 10)
	assert_eq(_reads(), 1)
	_show_for(20)

	assert_eq(_reads(), 2)


func test_a_count_starts_over_while_the_phone_sleeps() -> void:
	server.set_purchases("crate-deal", 2)
	_look()
	let_phone_sleep(SECONDS_TO_NEXT_DAY - 10)
	_show_for(6)
	assert_eq(_offer("crate-deal").remaining, 0)
	assert_eq(_offer("night-sale").is_on_sale, false)
	let_phone_sleep(10)
	_show_for(6)

	assert_eq(_offer("crate-deal").remaining, 2)


func test_an_offer_begins_while_the_phone_sleeps() -> void:
	_look()
	let_phone_sleep(SECONDS_PER_HOUR)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(0)

	assert_true(_offer("night-sale").is_on_sale)
	assert_eq(_reasons("night-sale"), [])


func test_a_level_that_was_just_reached_opens_an_offer() -> void:
	await client.upgrade("storehouse")
	await client.upgrade("barracks")
	_look()
	line.is_cut = true
	clock.advance(14.999)
	assert_eq(_reasons("builders-deal"), ["OFFER_LOCKED"])
	clock.advance(0.001)

	assert_eq(_reasons("builders-deal"), [])
	assert_eq(_offer("builders-deal").locked_by, [])


## Another of several servers can be a moment late. Nothing is spent then, and the client goes by
## the time of that server, so the offer is closed again for that moment.
func test_a_server_that_is_behind_refuses_for_a_moment() -> void:
	server.set_purchases("crate-deal", 2)
	_look()
	clock.advance(SECONDS_PER_HOUR)
	server._ahead_of_ticks_ms -= 300
	assert_eq(_reasons("night-sale"), [])
	assert_eq((await store.buy("night-sale")).reason, "OFFER_UNAVAILABLE")
	assert_eq(_reasons("night-sale"), ["OFFER_UNAVAILABLE"])
	clock.advance(0.3)
	assert_eq(_reasons("night-sale"), [])
	assert_true((await store.buy("night-sale")).ok)

	server._ahead_of_ticks_ms += 300
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	clock.advance(SECONDS_TO_NEXT_DAY - SECONDS_PER_HOUR - 0.3)
	server._ahead_of_ticks_ms -= 300
	assert_eq(_offer("crate-deal").remaining, 2)
	assert_eq((await store.buy("crate-deal")).reason, "PURCHASE_LIMIT_REACHED")
	assert_eq(_reasons("crate-deal"), ["PURCHASE_LIMIT_REACHED"])
	assert_eq(client.amount_of("gems"), 5)
	clock.advance(0.3)
	assert_eq(_offer("crate-deal").remaining, 2)
	assert_true((await store.buy("crate-deal")).ok)
	assert_eq(_offer("crate-deal").remaining, 1)


func test_does_not_ask_all_the_time_while_a_server_is_still_in_the_day_before() -> void:
	server.fill_storage()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(SECONDS_TO_NEXT_DAY)
	server._ahead_of_ticks_ms -= 20_000
	line.sent.clear()
	_show_for(40)

	assert_between(_reads(), 2, 6)
	assert_eq(store.time_until(_offer("crate-deal").resets_ms), SECONDS_PER_DAY - 40.0)


func test_a_purchase_counts_for_quests() -> void:
	client.quests.is_known()
	clock.advance(0)
	await store.buy("crate-deal")
	client.quests.is_known()
	clock.advance(0)

	var spender := client.quests.all()[-1]
	assert_eq([spender.id, spender.steps[0].progress], ["spender", 1])


## Any order can give the VIP points that an offer waits for.
func test_reads_again_after_another_order() -> void:
	_look()
	await client.daily_reward.claim()
	_look()

	assert_eq(_reads(), 2)


func test_a_pack_without_a_store_has_no_offers() -> void:
	await _play_with(null)
	_look()

	assert_true(store.is_known())
	assert_eq(store.offers(), [])
	assert_eq((await store.buy("crate-deal")).reason, "UNKNOWN_OFFER")


## The game and the server aren't updated at the same moment, and what the game's own pack says
## about the store doesn't matter, whatever it is.
func test_the_price_of_the_server_is_shown_and_paid() -> void:
	var deal := {"id": "deal", "currency": "food", "price": 30, "reward": {"items": {"key": 2}}}
	await _play_with([deal], [deal.merged({"price": 7}, true), {"id": 5, "price": "much"}])
	server.set_amount("food", 40)
	await client.sign_in()
	_look()
	assert_eq(_offer("deal").cost.resources, {"food": 30})

	assert_true((await store.buy("deal")).ok)
	assert_eq([client.amount_of("food"), client.items_of("key")], [10, 2])
	assert_eq(_reasons("deal"), ["INSUFFICIENT_RESOURCES"])


## Nobody says that the pack of the server is another one now.
func test_a_screen_that_stays_open_gets_a_new_price() -> void:
	var deal := {"id": "deal", "currency": "food", "price": 30, "reward": {}}
	await _play_with([deal])
	_look()
	server._store._offers["deal"].price = 40
	_show_for(299)
	assert_eq(_offer("deal").cost.resources, {"food": 30})
	_show_for(2)

	assert_eq(_offer("deal").cost.resources, {"food": 40})
	assert_eq(_reads(), 2)


func test_knows_nothing_of_the_player_before() -> void:
	_look()
	server.answer_delay_seconds = 1
	_buy("crate-deal")
	client.sign_out()
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_false(store.is_known())
	assert_eq(store.offers(), [])

	# What the player before had under way is nothing to this one.
	clock.advance(1)
	server.answer_delay_seconds = 0
	await client.sign_in()
	assert_true((await store.buy("crate-deal")).ok)
	assert_eq(line.sent_to("/crate-deal/purchase").size(), 2)


func test_the_fake_server_puts_an_offer_on_sale_for_a_time() -> void:
	server.set_offer_times("night-sale", 5, 15)
	_look()
	assert_eq(store.time_until(_offer("night-sale").begins_ms), 5.0)
	clock.advance(5)
	assert_true((await store.buy("night-sale")).ok)
	clock.advance(10)
	assert_eq((await store.buy("night-sale")).reason, "OFFER_UNAVAILABLE")

	server.set_offer_times("night-sale", 0)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	assert_eq(store.time_until(_offer("night-sale").ends_ms), INF)


## Signs in on a server whose pack has these offers, or no store. The game has the same pack, or one
## with offers of its own.
func _play_with(offers: Variant, own_offers: Variant = offers) -> void:
	client.sign_out()
	server = FourXFakeServer.new(_pack_with(offers), clock)
	line.switch_to(server)
	client.free()
	client = FourXClient.new(line, _pack_with(own_offers), sessions, clock)
	add_child_autofree(client)
	store = client.store
	assert_true((await client.sign_in()).ok)
	line.sent.clear()


func _pack_with(offers: Variant) -> PackInMemory:
	var kinds := {
		"resources": [{"id": "food", "defaultStorage": 100}],
		"buildings": [{"id": "hall", "levels": [{"buildSeconds": 1}]}],
	}
	if offers != null:
		kinds["store"] = offers
	return PackInMemory.new(kinds)


func _buy(offer_id: String) -> void:
	@warning_ignore("missing_await")
	_keep_result(offer_id)


func _keep_result(offer_id: String) -> void:
	results.append(await store.buy(offer_id))


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	store.offers()
	clock.advance(0)


## Asks four times a second, like a screen that is shown.
func _show_for(seconds: float) -> void:
	store.offers()
	for quarter: int in int(seconds * 4):
		clock.advance(0.25)
		store.offers()


func _offer(offer_id: String) -> FourXOffer:
	for offer: FourXOffer in store.offers():
		if offer.id == offer_id:
			return offer

	return null


## What is left of the offers with a daily, a weekly, a monthly and a lasting limit.
func _remaining() -> Array:
	return ["crate-deal", "weekly-planks", "monthly-gems", "first-steps"].map(
		func(offer_id: String) -> int: return _offer(offer_id).remaining
	)


func _reasons(offer_id: String) -> Array[String]:
	return reasons(store.missing_for(offer_id))


## Reads of the store.
func _reads() -> int:
	return line.sent_to("/store").size()
