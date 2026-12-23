extends "scenario_test.gd"
## The store: what is on sale, buying it, and limits that start over.
##
## The scenarios start on Thursday, 1 January, at midnight. A day starts at 4, and a week on
## Saturday. So the month before ends four hours after the start.

const SECONDS_TO_NEXT_DAY := 4 * SECONDS_PER_HOUR


func test_sells_for_resources_and_items() -> void:
	await client.sign_in()
	await _look()
	assert_eq(
		client.store.offers().map(func(offer: FourXOffer) -> String: return offer.id),
		[
			"crate-deal",
			"weekly-planks",
			"monthly-gems",
			"first-steps",
			"permit-trade",
			"builders-deal",
			"patron-deal",
			"night-sale",
		]
	)
	await _expect_no_sale("wand/of ice", "UNKNOWN_OFFER")
	await _expect_no_sale("permit-trade", "INSUFFICIENT_ITEMS")

	assert_true((await client.store.buy("crate-deal")).ok)
	assert_eq([client.amount_of("gems"), client.items_of("food-crate")], [4, 1])
	assert_eq(_find("crate-deal").remaining, 1)
	# It gives a gem back, and more food than there is room for.
	assert_true((await client.store.buy("first-steps")).ok)
	assert_eq([client.amount_of("gems"), client.items_of("permit")], [3, 2])
	assert_eq(client.amount_of("food"), 1000)
	await _expect_no_sale("first-steps", "PURCHASE_LIMIT_REACHED")

	assert_true((await client.store.buy("permit-trade")).ok)
	assert_true((await client.store.buy("permit-trade")).ok)
	assert_eq([client.items_of("permit"), client.items_of("speed-up")], [0, 6])
	await _expect_no_sale("permit-trade", "INSUFFICIENT_ITEMS")


## Something else is missing too, every time.
func test_refuses_for_the_first_thing_that_is_missing() -> void:
	await client.sign_in()
	await client.store.buy("crate-deal")
	await client.store.buy("crate-deal")
	await client.upgrade("sawmill")
	await client.upgrade("storehouse")
	# The sawmill uses up all the wood.
	await pass_time(300)
	assert_eq(client.amount_of("wood"), 0)
	await _expect_no_sale("night-sale", "OFFER_UNAVAILABLE")
	await _expect_no_sale("builders-deal", "OFFER_LOCKED")
	await _expect_no_sale("weekly-planks", "INSUFFICIENT_RESOURCES")

	assert_true((await client.store.buy("first-steps")).ok)
	await _expect_no_sale("first-steps", "PURCHASE_LIMIT_REACHED")
	await _expect_no_sale("patron-deal", "OFFER_LOCKED")


func test_a_limit_starts_over_with_the_day_the_week_and_the_month() -> void:
	await client.sign_in()
	await client.store.buy("crate-deal")
	await client.store.buy("crate-deal")
	await client.store.buy("weekly-planks")
	await client.store.buy("monthly-gems")
	await pass_time(SECONDS_TO_NEXT_DAY - 0.1)
	await _expect_no_sale("crate-deal", "PURCHASE_LIMIT_REACHED")
	await _expect_no_sale("monthly-gems", "PURCHASE_LIMIT_REACHED")

	# The first of January begins, and with it the month.
	await pass_time(0.1)
	await _expect_left("crate-deal", 2)
	await _expect_left("weekly-planks", 0)
	await _expect_left("monthly-gems", 1)
	assert_true((await client.store.buy("crate-deal")).ok)
	assert_true((await client.store.buy("monthly-gems")).ok)
	await _expect_left("crate-deal", 1)

	await sleep_days(1)
	await _expect_left("crate-deal", 2)
	await _expect_no_sale("weekly-planks", "PURCHASE_LIMIT_REACHED")
	await sleep_days(1)
	assert_true((await client.store.buy("weekly-planks")).ok)
	await sleep_days(28)
	await _expect_no_sale("monthly-gems", "PURCHASE_LIMIT_REACHED")
	await sleep_days(1)
	assert_true((await client.store.buy("monthly-gems")).ok)
	await _expect_left("weekly-planks", 1)

	# Nothing was bought for two years, and one of them has a 29 February.
	await sleep_days(27 + 365 + 365)
	await _expect_left("monthly-gems", 1)
	await _expect_left("first-steps", 1)
	await client.store.buy("monthly-gems")
	await sleep_days(1)
	await _expect_left("monthly-gems", 0)
	await sleep_days(1)
	await _expect_left("monthly-gems", 1)


func test_an_offer_begins_and_ends() -> void:
	await client.sign_in()
	await pass_time(SECONDS_PER_HOUR - 0.1)
	await _expect_no_sale("night-sale", "OFFER_UNAVAILABLE")
	await pass_time(0.1)
	assert_true(_find("night-sale").is_on_sale)
	assert_true((await client.store.buy("night-sale")).ok)
	assert_eq(client.amount_of("planks"), 5)

	await pass_time(1.5 * SECONDS_PER_HOUR + 0.4)
	await _expect_no_sale("night-sale", "PURCHASE_LIMIT_REACHED")
	await pass_time(0.1)
	await _expect_no_sale("night-sale", "OFFER_UNAVAILABLE")


func test_a_level_opens_an_offer() -> void:
	await client.sign_in()
	await _expect_no_sale("builders-deal", "OFFER_LOCKED")
	assert_eq(client.store.missing_for("builders-deal").size(), 2)
	await client.upgrade("storehouse")
	await pass_time(9.9)
	await _expect_no_sale("builders-deal", "OFFER_LOCKED")
	await pass_time(0.1)
	assert_eq(client.store.missing_for("builders-deal").size(), 1)
	await client.research("archery")
	await pass_time(60)

	assert_true((await client.store.buy("builders-deal")).ok)
	assert_eq(client.items_of("build-speed-up"), 1)
	# Nobody has a VIP level yet.
	await _expect_no_sale("patron-deal", "OFFER_LOCKED")


## The last one is answered on the next day, and counts for the day before.
func test_a_purchase_whose_answer_got_lost_runs_once() -> void:
	await client.sign_in()
	await _look()
	line.lost_answers = 1
	start(client.store.buy.bind("crate-deal"))
	await pass_time(1)
	assert_true(results[0].ok)
	assert_eq([client.amount_of("gems"), client.items_of("food-crate")], [4, 1])
	assert_eq(_find("crate-deal").remaining, 1)

	await pass_time(SECONDS_TO_NEXT_DAY - 2)
	# A read gets a new token first, so that both answers that get lost are to the purchase.
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	line.lost_answers = 2
	start(client.store.buy.bind("crate-deal"))
	await pass_time(3)
	assert_true(results[1].ok)
	assert_eq([client.amount_of("gems"), client.items_of("food-crate")], [3, 2])
	await _expect_left("crate-deal", 2)


func test_quests_count_purchases() -> void:
	await client.sign_in()
	await client.store.buy("crate-deal")
	assert_eq(await _spender(), [1, 0])
	await client.store.buy("first-steps")
	assert_eq(await _spender(), [3, 0])
	await client.store.buy("weekly-planks")
	await client.store.buy("builders-deal")
	assert_eq(await _spender(), [3, 0])
	await client.store.buy("permit-trade")
	assert_eq(await _spender(), [3, 1])
	assert_eq((await client.quests.claim("spender", 0)).reward.resources, {"planks": 5})

	# The other step is paid at the start of the next day.
	assert_eq(client.amount_of("planks"), 35)
	await sleep_days(1)
	assert_eq(client.amount_of("planks"), 36)
	assert_eq(await _spender(), [0, 0])


## The points of the quest that counts purchases, asked like a screen that comes into view.
func _spender() -> Array:
	client.quests.is_known()
	await pass_time(0)

	var steps: Array[FourXQuestStep] = []
	for quest: FourXQuest in client.quests.all():
		if quest.id == "spender":
			steps = quest.steps
	return steps.map(func(step: FourXQuestStep) -> int: return step.progress)


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	client.store.offers()
	await pass_time(0)


func _expect_left(offer_id: String, count: int) -> void:
	await _look()
	assert_eq(_find(offer_id).remaining, count, offer_id)


## The server refuses for the first thing that the client said was missing.
func _expect_no_sale(offer_id: String, reason: String) -> void:
	await _look()
	assert_eq(reasons(client.store.missing_for(offer_id))[0], reason, offer_id)
	assert_eq((await client.store.buy(offer_id)).reason, reason, offer_id)


func _find(offer_id: String) -> FourXOffer:
	for offer: FourXOffer in client.store.offers():
		if offer.id == offer_id:
			return offer

	return null
