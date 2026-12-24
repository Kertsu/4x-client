extends "support/client_test.gd"
## VIP: where the player stands, and hearing of a new level whatever the game shows.
##
## The ladder of the pack needs 5, 8 and 14 points. A medal gives 5 of them, a name tag 1, and every
## gem that is spent 1.

const PackInMemory := preload("support/pack_in_memory.gd")

const SECONDS_PER_DAY := 24 * 3600

var vip: FourXVip
var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	vip = client.vip
	server.set_items("medal", 9)
	server.set_items("name-tag", 9)


func test_knows_only_the_pack_before_signing_in() -> void:
	assert_false(vip.is_known())
	assert_eq([vip.level(), vip.points(), vip.last_level()], [0, 0, 3])
	assert_eq(_ladder(), [0, 0, 5, 8, 14, 0])
	assert_eq(line.sent, [])


func test_is_read_when_the_player_comes_in() -> void:
	server.set_vip_level(2, 3)
	vip.changed.connect(_note.bind("read"))
	await client.sign_in()

	assert_true(vip.is_known())
	assert_eq([vip.level(), vip.points(), vip.last_level()], [2, 11, 3])
	assert_eq(_ladder(), [0, 0, 5, 8, 14, 0])
	assert_eq(news, ["read", "changed"])
	assert_eq(_reads(), 1)


func test_an_item_gives_points_and_a_level() -> void:
	await client.sign_in()
	assert_eq(client.missing_for_item("name-tag", 4), [])
	assert_true((await client.use_item("name-tag", 4)).ok)
	clock.advance(0)
	assert_eq([vip.level(), vip.points(), finished()], [0, 4, []])

	await client.use_item("name-tag")
	clock.advance(0)
	assert_eq([vip.level(), vip.points(), finished()], [1, 5, ["vip 1"]])
	assert_eq(client.items_of("name-tag"), 4)


func test_a_purchase_gives_points_and_a_level() -> void:
	server.set_vip_level(0, 4)
	await client.sign_in()
	await client.store.buy("permit-trade")
	await client.store.buy("weekly-planks")
	clock.advance(0)
	assert_eq([vip.points(), finished()], [4, []])

	await client.store.buy("crate-deal")
	clock.advance(0)
	assert_eq([vip.points(), finished()], [5, ["vip 1"]])


func test_the_daily_reward_gives_points_and_a_level() -> void:
	server.set_streak(1)
	await client.sign_in()
	client.daily_reward.is_known()
	clock.advance(0)
	assert_eq(client.daily_reward.next_vip_points(), 5)
	assert_eq((await client.daily_reward.claim()).vip_points, 5)
	clock.advance(0)

	assert_eq([vip.points(), finished()], [5, ["vip 1"]])
	assert_eq(client.daily_reward.next_vip_points(), 5)
	server.set_streak(0)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.daily_reward.is_known()
	clock.advance(0)
	assert_eq(client.daily_reward.next_vip_points(), 0)


## One order is one step up, however many levels it is worth.
func test_levels_that_were_skipped_are_told_as_one() -> void:
	await client.sign_in()
	await client.use_item("medal", 2)
	clock.advance(1)
	assert_eq(finished(), ["vip 2"])

	await client.use_item("medal")
	clock.advance(1)
	assert_eq(finished(), ["vip 2", "vip 3"])
	await client.use_item("medal")
	clock.advance(1)
	assert_eq([vip.points(), finished()], [20, ["vip 2", "vip 3"]])


## What gives no points costs no read, and neither does time.
func test_reads_nothing_after_other_orders() -> void:
	server.set_level("barracks", 1)
	server.set_items("food-crate", 1)
	await client.sign_in()
	line.sent.clear()
	await client.upgrade("farm")
	await client.train("guard", 1)
	await client.use_item("food-crate")
	await client.profile.set_avatar("second")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(SECONDS_PER_DAY)

	assert_eq(_reads(), 0)


func test_asking_all_the_time_sends_no_request() -> void:
	await client.sign_in()
	line.sent.clear()
	for quarter: int in 400:
		clock.advance(0.25)
		assert_eq([vip.is_known(), vip.level(), vip.points_for(1)], [true, 0, 5])

	assert_eq(_reads(), 0)


func test_is_read_again_after_a_sleep_when_somebody_asks() -> void:
	await client.sign_in()
	server.set_vip_level(1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_eq(finished(), [])
	vip.level()
	clock.advance(0)

	assert_eq(finished(), ["vip 1"])


func test_a_game_without_vip_reads_nothing() -> void:
	await _play_with(null)
	await client.use_item("medal")
	await client.store.buy("deal")
	await client.daily_reward.claim()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)

	assert_true(vip.is_known())
	assert_eq([vip.level(), vip.points(), vip.last_level()], [0, 0, 0])
	assert_eq([vip.points_for(0), vip.points_for(1)], [0, 0])
	assert_eq(_reads(), 0)


## The first of the two is sent again, and the order runs once.
func test_a_lost_answer_does_not_lose_the_level() -> void:
	server.set_streak(1)
	server.set_amount("gems", 9)
	await client.sign_in()
	var levels := ["vip 1", "vip 2", "vip 3"]
	var orders: Array[Callable] = [
		client.use_item.bind("medal"),
		client.daily_reward.claim,
		client.store.buy.bind("first-steps"),
	]
	server.set_vip_level(0)
	for index: int in orders.size():
		line.lost_answers = 1
		_start(orders[index])
		clock.advance(5)
		if index == 2:
			await client.use_item("name-tag", 2)
			clock.advance(5)
		assert_true(results[-1].ok)
		assert_eq(finished(), levels.slice(0, index + 1))


## Here the client gives the order up, and nobody knows whether it ran.
func test_a_level_is_told_when_the_connection_is_back() -> void:
	server.set_streak(1)
	var orders: Array[Callable] = [
		client.use_item.bind("medal"),
		client.daily_reward.claim,
		client.store.buy.bind("crate-deal"),
	]
	await client.sign_in()
	for order: Callable in orders:
		server.set_vip_level(0, 4)
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		vip.level()
		clock.advance(1)
		news.clear()
		line.lost_answers = 1
		_start(order)
		line.is_cut = true
		clock.advance(31)
		assert_eq(results[-1].reason, FourXResult.NO_ANSWER)
		assert_eq([vip.points(), finished()], [4, []])

		line.is_cut = false
		clock.advance(60)
		assert_eq(finished().size(), 1)
		assert_gt(vip.level(), 0)


func test_an_order_that_never_ran_brings_no_level() -> void:
	await client.sign_in()
	line.is_cut = true
	_start(client.use_item.bind("medal"))
	clock.advance(31)
	line.is_cut = false
	clock.advance(60)

	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq([vip.points(), finished()], [0, []])


## The answer about the level can get lost, too.
func test_a_level_is_told_once_when_its_own_read_gets_lost() -> void:
	await client.sign_in()
	await client.use_item("name-tag", 4)
	clock.advance(1)
	line.seconds_back = 1
	_start(client.use_item.bind("name-tag"))
	clock.advance(1.5)
	line.lost_answers = 1
	clock.advance(60)

	assert_eq([vip.points(), finished()], [5, ["vip 1"]])


## The read of the level that the player had leaves first, however fast the game is.
func test_an_order_right_after_signing_in_tells_its_level() -> void:
	server.set_streak(1)
	line.seconds_back = 1
	_start(_sign_in_and_claim)
	clock.advance(2)
	assert_true(client.is_signed_in())
	assert_false(vip.is_known())
	clock.advance(10)

	assert_true(results[0].ok)
	assert_eq(finished(), ["vip 1"])


## Nothing else gets through either, so the order waits for its turn.
func test_the_first_read_stays_first_when_it_gets_lost() -> void:
	server.set_vip_level(0, 4)
	line.seconds_back = 0.5
	_start(client.sign_in)
	clock.advance(1.1)
	assert_true(client.is_signed_in())
	line.lost_answers = 1
	_start(client.store.buy.bind("crate-deal"))
	clock.advance(20)

	assert_true(results[1].ok)
	assert_eq(finished(), ["vip 1"])


func test_the_first_read_stays_first_on_a_busy_server() -> void:
	line.seconds_back = 0.5
	_start(client.sign_in)
	clock.advance(1.1)
	server.is_busy = true
	line.lost_answers = 1
	_start(client.use_item.bind("medal"))
	clock.advance(5)
	server.is_busy = false
	clock.advance(20)

	assert_true(results[1].ok)
	assert_eq(finished(), ["vip 1"])


## The first order is given up, because nobody can know yet that only this read gets no answer.
func test_orders_do_not_wait_for_a_read_that_alone_gets_no_answer() -> void:
	line.silent_path = "/vip"
	await client.sign_in()
	_start(client.upgrade.bind("farm"))
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	clock.advance(20)
	_start(client.upgrade.bind("farm"))
	_start(client.use_item.bind("medal"))
	clock.advance(1)

	assert_eq(results.size(), 3)
	assert_true(results[1].ok and results[2].ok)
	line.silent_path = ""
	clock.advance(60)
	assert_eq([vip.level(), finished()], [1, ["farm 2"]])


func test_orders_do_not_wait_for_a_read_that_alone_meets_a_busy_server() -> void:
	line.busy_path = "/vip"
	await client.sign_in()
	client.quests.is_known()
	_start(client.upgrade.bind("farm"))
	clock.advance(10)

	assert_true(results[0].ok)


## A screen that asks for something else shows it sooner, and is not held up itself.
func test_other_reads_go_on_while_the_first_one_gets_no_answer() -> void:
	line.silent_path = "/vip"
	await client.sign_in()
	client.quests.is_known()
	clock.advance(5)
	assert_true(client.quests.is_known())
	client.store.is_known()
	clock.advance(5)
	assert_true(client.store.is_known())
	_start(client.upgrade.bind("farm"))
	clock.advance(1)

	assert_true(results[0].ok)


## Also on a server that answers at once.
func test_a_level_is_told_after_the_result_of_its_order() -> void:
	server.set_streak(1)
	await client.sign_in()
	for order: Callable in [
		client.use_item.bind("medal"),
		client.daily_reward.claim,
		client.store.buy.bind("first-steps")
	]:
		server.set_vip_level(0, 4)
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		vip.level()
		clock.advance(1)
		news.clear()
		assert_true((await _give(order)).ok)
		assert_eq(finished(), [])
		clock.advance(0)
		assert_eq(finished().size(), 1)


func test_several_orders_at_once_tell_the_level_they_lead_to() -> void:
	server.set_streak(1)
	line.seconds_back = 0.2
	_start(client.sign_in)
	clock.advance(5)
	_start(client.use_item.bind("medal"))
	_start(client.daily_reward.claim)
	_start(client.use_item.bind("medal"))
	clock.advance(20)

	assert_eq([vip.points(), finished()], [15, ["vip 3"]])


func test_an_item_that_only_the_server_knows_can_give_a_level() -> void:
	await _play_with([0, 5])
	client.vip.level_reached.connect(func(level: int) -> void: _note("vip %d" % level))
	client._pack.items.clear()
	assert_true((await client.use_item("medal")).ok)
	clock.advance(0)

	assert_eq([vip.level(), news], [1, ["vip 1"]])


func test_the_level_from_before_is_no_news() -> void:
	await client.sign_in()
	await client.use_item("medal")
	clock.advance(1)
	news.clear()
	restart()
	await client.sign_in()
	clock.advance(1)

	assert_eq([client.vip.level(), finished()], [1, []])


## The player went on somewhere else in between.
func test_the_level_from_another_phone_is_no_news() -> void:
	await client.sign_in()
	server.end_session()
	await client.upgrade("farm")
	assert_false(client.is_signed_in())
	server.set_vip_level(2)
	await client.sign_in()
	clock.advance(1)

	assert_eq([vip.level(), finished()], [2, []])


## The next player starts below the one before, and what they reach is news again.
func test_every_player_has_a_level_of_their_own() -> void:
	await client.sign_in()
	await client.use_item("medal", 2)
	clock.advance(1)
	client.sign_out()
	assert_false(vip.is_known())
	assert_eq([vip.level(), vip.points()], [0, 0])

	await client.sign_in()
	assert_eq([vip.level(), vip.points()], [0, 0])
	server.set_items("medal", 1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await client.use_item("medal")
	clock.advance(1)
	assert_eq(finished(), ["vip 2", "vip 1"])


## The second level lets a base send another march, train more at once, and take another name.
func test_the_base_has_what_a_level_gives_when_it_is_told() -> void:
	server.set_vip_level(1, 2)
	line.seconds_back = 1
	_start(client.sign_in)
	clock.advance(5)
	var seen: Array = []
	vip.changed.connect(func() -> void: seen.append("changed"))
	vip.level_reached.connect(
		func(level: int) -> void: seen.append([level, vip.level(), client.marches.limit()])
	)
	var limit := client.marches.limit()
	_start(client.store.buy.bind("crate-deal"))
	clock.advance(10)

	assert_eq(seen, ["changed", [2, 2, limit + 1]])


func test_a_game_can_sign_out_when_it_hears_of_a_level() -> void:
	await client.sign_in()
	vip.changed.connect(client.sign_out)
	await client.use_item("medal")
	clock.advance(10)

	assert_false(client.is_signed_in())
	assert_eq(finished(), [])


## The game and the server aren't updated at the same moment.
func test_a_bar_fits_when_the_pack_is_not_the_one_of_the_server() -> void:
	var ladders := [[0], [0, 4], [0, 10, 20], [0, 2, 3, 4], [0, 30, 60, 90, 120], [0, 5, 8]]
	for own: Array in ladders:
		for of_server: Array in ladders:
			for points: int in [0, 2, 4, 5, 9, 25, 200]:
				await _play_with(own, of_server)
				server.set_vip_level(0, points)
				client.notification(NOTIFICATION_APPLICATION_RESUMED)
				vip.is_known()
				clock.advance(0)
				_expect_a_fitting_bar(own, of_server, points)


func test_the_number_of_the_server_counts_for_the_next_level() -> void:
	await _play_with([0, 10, 20], [0, 3, 9, 40])
	server.set_vip_level(1, 1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	vip.is_known()
	clock.advance(0)
	assert_eq([vip.level(), vip.points(), vip.last_level()], [1, 4, 2])
	# It has 4 points, so the first level can't take 10.
	assert_eq(_ladder(), [0, 0, 4, 9, 0, 0])


func test_a_level_opens_an_offer() -> void:
	server.set_level("storehouse", 1)
	await client.sign_in()
	client.store.is_known()
	clock.advance(0)
	assert_eq(_locks("patron-deal"), [1])
	assert_eq((await client.store.buy("patron-deal")).reason, "OFFER_LOCKED")

	await client.use_item("medal")
	clock.advance(0)
	assert_eq(_locks("patron-deal"), [], "without a read of the store")
	assert_true((await client.store.buy("patron-deal")).ok)


## The server only says that something is missing. Which of the two it is, follows from the level.
func test_a_level_the_player_has_does_not_lock_an_offer() -> void:
	server.set_vip_level(1)
	await client.sign_in()
	client.store.is_known()
	clock.advance(0)

	var locks := _offer("patron-deal").locked_by
	assert_eq([locks.size(), locks[0].any_of[0].id], [1, "storehouse"])


## The store goes on with the last word of the server.
func test_an_offer_is_locked_as_the_server_says_while_the_level_is_unknown() -> void:
	server.set_vip_level(1)
	server.set_level("storehouse", 1)
	line.failing_path = "/vip"
	await client.sign_in()
	client.store.is_known()
	clock.advance(0)
	assert_false(vip.is_known())
	assert_eq(_locks("patron-deal"), [])

	server.set_vip_level(0)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.store.is_known()
	clock.advance(0)
	assert_eq(_locks("patron-deal"), [1])


func test_a_level_gives_the_right_to_rename() -> void:
	await client.sign_in()
	assert_eq(_missing_for_name(), ["RENAME_NOT_ALLOWED"])
	assert_eq((await client.profile.rename("Rex")).reason, "RENAME_NOT_ALLOWED")

	await client.use_item("medal", 2)
	clock.advance(0)
	assert_eq(_missing_for_name(), [])
	assert_true((await client.profile.rename("Rex")).ok)
	# The last level doesn't give it.
	await client.use_item("medal", 2)
	clock.advance(100)
	assert_eq(_missing_for_name("Max"), ["RENAME_NOT_ALLOWED"])


func test_leaves_the_right_to_rename_to_the_server_while_the_level_is_unknown() -> void:
	line.failing_path = "/vip"
	await client.sign_in()

	assert_false(vip.is_known())
	assert_eq(_missing_for_name(), [])


func test_a_freed_client_leaves_nothing_behind() -> void:
	await client.sign_in()
	await client.use_item("medal")
	var held := _hold_weakly()
	vip = null
	client.free()

	for each: WeakRef in held:
		assert_true(each.get_ref() == null)


func test_the_fake_server_has_no_level_that_the_pack_has_not() -> void:
	server.set_vip_level(4)
	assert_push_error("no VIP level 4")
	server.set_vip_level(-1)
	assert_push_error("no VIP level -1")
	await client.sign_in()

	assert_eq([vip.level(), vip.points()], [0, 0])


## In a function of its own, because a test holds what it has named until it ends.
func _hold_weakly() -> Array[WeakRef]:
	return [weakref(client.vip), weakref(client._vip_standing)]


## From one level below the first to one above the last.
func _ladder() -> Array:
	return range(-1, 5).map(func(level: int) -> int: return vip.points_for(level))


func _expect_a_fitting_bar(own: Array, of_server: Array, points: int) -> void:
	var case := "%s on %s with %d" % [own, of_server, points]
	var level := of_server.filter(func(enough: int) -> bool: return enough <= points).size() - 1
	assert_eq([vip.level(), vip.points()], [level, points], case)
	assert_true(vip.points_for(level) <= points, case)
	assert_eq(vip.last_level() == level, level == of_server.size() - 1, case)
	if level < vip.last_level():
		var needed: int = of_server[level + 1]
		assert_eq(vip.points_for(level + 1), needed, case)
	for higher: int in range(1, vip.last_level() + 1):
		assert_true(vip.points_for(higher) >= vip.points_for(higher - 1), case)
	assert_eq(vip.points_for(vip.last_level() + 1), 0, case)


## Signs in on a server whose pack has a VIP ladder of these points, or none. The game has the same
## pack, or one with another ladder.
func _play_with(own: Variant, of_server: Variant = own) -> void:
	client.free()
	server = FourXFakeServer.new(_pack_with(of_server), clock)
	line.switch_to(server)
	sessions = SessionMemory.new()
	client = FourXClient.new(line, _pack_with(own), sessions, clock)
	add_child_autofree(client)
	vip = client.vip
	server.set_items("medal", 1)
	assert_true((await client.sign_in()).ok)


func _pack_with(ladder: Variant) -> PackInMemory:
	var kinds := {
		"resources": [{"id": "gems", "premium": true, "starting": 9}],
		"buildings": [],
		"items": [{"id": "medal", "effect": {"type": "vipPoints", "amount": 5}}],
		"store": [{"id": "deal", "currency": "gems", "price": 1, "reward": {}}],
		"signIn": {"days": [{"reward": {"resources": {"gems": 1}}}]},
	}
	if ladder != null:
		var points: Array = ladder
		kinds["vip"] = {
			"levels": points.map(func(needed: int) -> Dictionary: return {"points": needed})
		}
	return PackInMemory.new(kinds)


func _sign_in_and_claim() -> FourXResult:
	await client.sign_in()
	return await client.daily_reward.claim()


func _give(order: Callable) -> FourXResult:
	return await order.call()


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _offer(offer_id: String) -> FourXOffer:
	for offer: FourXOffer in client.store.offers():
		if offer.id == offer_id:
			return offer

	return null


## The VIP levels that an offer still asks for.
func _locks(offer_id: String) -> Array:
	return _offer(offer_id).locked_by.map(func(entry: FourXMissing) -> int: return entry.needed)


func _missing_for_name(new_name: String = "Rex") -> Array[String]:
	return reasons(client.profile.missing_for_rename(new_name))


func _reads() -> int:
	return line.sent_to("/vip").size()
