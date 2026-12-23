extends "../support/client_test.gd"
## The store of the fake server, asked without what the client makes of it.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_PER_DAY := 24 * 3600


func test_a_limit_holds_for_its_day_week_or_month() -> void:
	# It is Thursday, 1 January, and a day of this pack starts at midnight.
	var offers := ["daily", "weekly", "monthly"].map(
		func(kind: String) -> Dictionary: return _offer(kind, {"limit": 1, "limitResets": kind})
	)
	await _play_with(offers + [_offer("once", {"limit": 1})])
	for offer_id: String in ["daily", "weekly", "monthly", "once"]:
		assert_eq((await _buy(offer_id)).status, 200)
		assert_eq((await _buy(offer_id)).code(), "PURCHASE_LIMIT_REACHED")
	assert_eq(await _purchased(), [1.0, 1.0, 1.0, 1.0])

	server.skip(SECONDS_PER_DAY)
	assert_eq(await _purchased(), [0.0, 1.0, 1.0, 1.0])
	server.skip(3 * SECONDS_PER_DAY)
	assert_eq(await _purchased(), [0.0, 0.0, 1.0, 1.0])
	server.skip(27 * SECONDS_PER_DAY)
	assert_eq(await _purchased(), [0.0, 0.0, 0.0, 1.0])
	server.skip(4000 * SECONDS_PER_DAY)
	assert_eq(await _purchased(), [0.0, 0.0, 0.0, 1.0])


## Like on the engine, a server that is behind doesn't start the count of the day before again.
func test_what_was_bought_on_the_next_day_counts_on_a_server_that_is_behind() -> void:
	await _play_with([_offer("daily", {"limit": 1, "limitResets": "daily"})])
	server.skip(SECONDS_PER_DAY)
	await _buy("daily")
	server._ahead_of_ticks_ms -= 1000

	assert_eq((await _buy("daily")).code(), "PURCHASE_LIMIT_REACHED")
	var starts_over: String = (await _view()).limitResetsAt
	assert_eq(starts_over, "2026-01-03T00:00:00.000Z")


func test_refuses_in_the_order_of_the_engine() -> void:
	var hall := {"levels": [{"buildingId": "hall", "level": 2}]}
	var later := "2026-01-01T00:00:10Z"
	var offer := {"requires": hall, "limit": 1, "price": 500, "availableFrom": later}
	await _play_with([_offer("deal", offer), _offer("vip", {"requires": {"vipLevel": 1}})])
	server.set_purchases("deal", 1)

	await _expect_refusal("none", 400, "UNKNOWN_OFFER")
	await _expect_refusal("vip", 403, "OFFER_LOCKED")
	await _expect_refusal("deal", 409, "OFFER_UNAVAILABLE")
	server.skip(10)
	await _expect_refusal("deal", 403, "OFFER_LOCKED")
	server.set_level("hall", 2)
	await _expect_refusal("deal", 409, "PURCHASE_LIMIT_REACHED")
	server.set_purchases("deal", 0)
	await _expect_refusal("deal", 409, "INSUFFICIENT_RESOURCES")


func test_takes_the_price_before_it_gives_the_reward() -> void:
	var swap := {"price": 50, "reward": {"resources": {"food": 70}}}
	await _play_with([_offer("swap", swap)])
	server.set_amount("food", 100)

	var amount: float = (await _buy("swap")).body.resources.food.amount
	assert_eq(amount, 100.0)


func test_a_purchase_that_is_sent_again_runs_once() -> void:
	await _play_with([_offer("deal", {})])
	var purchase := _purchase("deal")
	await _send(purchase)
	server.skip(SECONDS_PER_DAY)

	assert_eq((await _send(purchase)).status, 200)
	assert_eq(await _purchased(), [1.0])


func test_purchases_are_each_players_own() -> void:
	await _play_with([_offer("deal", {"limit": 1})])
	await _buy("deal")
	client.sign_out()
	await client.sign_in()

	assert_eq(await _purchased(), [0.0])


func test_says_what_it_can_not_read() -> void:
	await _play_with([_offer("deal", {"price": "much"})])

	assert_push_error("store[0].price should be a number")


## An offer for 10 food that is always on sale, with `changes`.
func _offer(id: String, changes: Dictionary) -> Dictionary:
	var plain := {"id": id, "currency": "food", "price": 10, "reward": {"items": {"key": 1}}}
	return changes.merged(plain)


func _play_with(offers: Array) -> void:
	var pack := {
		"resources": [{"id": "food", "starting": 100, "defaultStorage": 100}],
		"buildings":
		[{"id": "hall", "startingLevel": 1, "levels": [{"buildSeconds": 0}, {"buildSeconds": 0}]}],
		"store": offers,
	}
	server = FourXFakeServer.new(PackInMemory.new(pack), clock)
	line.switch_to(server)
	await client.sign_in()


func _expect_refusal(offer_id: String, status: int, code: String) -> void:
	var answer := await _buy(offer_id)
	assert_eq([answer.status, answer.code()], [status, code])


func _buy(offer_id: String) -> Answer:
	return await _send(_purchase(offer_id))


func _purchase(offer_id: String) -> FourXConnection.Request:
	return RequestScript.action(_path("/store/%s/purchase" % offer_id), null)


## How often each offer was bought.
func _purchased() -> Array:
	var offers: Array = (await _send(RequestScript.read(_path("/store")))).body.offers
	return offers.map(func(offer: Dictionary) -> float: return offer.purchased)


func _view() -> Dictionary:
	return (await _send(RequestScript.read(_path("/store")))).body.offers[0]


func _path(under_the_base: String) -> String:
	return "/bases/%s%s" % [sessions.find_session("line").base_id, under_the_base]


## Over the client's courier, which gets a new token when a day has passed.
func _send(request: FourXConnection.Request) -> Answer:
	return await client._courier.deliver(request)
