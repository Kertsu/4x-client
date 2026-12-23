extends "support/client_test.gd"
## Who defends the base, as a game sees it: asking, letting formations guard it, and listening.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

var formations: FourXFormations
var results: Array[FourXResult]


func before_each() -> void:
	super()
	formations = client.formations
	results = []
	server.set_units("guard", 20)


func test_knows_nothing_before_signing_in() -> void:
	assert_eq(formations.garrison(), {})
	assert_false(formations.is_defending(0))
	assert_eq((await formations.set_defending(0, true)).reason, "NOT_SIGNED_IN")
	assert_eq(line.sent.size(), 0)


func test_a_formation_guards_the_base_until_it_is_told_not_to() -> void:
	server.set_formation(0, {"guard": 5})
	await client.sign_in()
	watch_signals(formations)
	assert_eq(_defending(), [false, false])
	assert_eq(formations.garrison(), {})

	assert_true((await formations.set_defending(0, true)).ok)
	assert_signal_emit_count(formations, "changed", 1)
	assert_eq(_defending(), [true, false])
	assert_eq(formations.garrison(), {"guard": 5})
	assert_eq(formations.find(0), {"guard": 5})

	assert_true((await formations.set_defending(0, false)).ok)
	assert_eq(_defending(), [false, false])
	assert_eq(formations.garrison(), {})
	assert_eq(formations.find(0), {"guard": 5})


## A game wants to warn in both cases, with other words.
func test_tells_why_nobody_defends() -> void:
	await client.sign_in()
	assert_eq([formations.garrison(), _defending()], [{}, [false, false]])
	assert_true((await formations.set_defending(1, true)).ok)
	assert_eq([formations.garrison(), _defending()], [{}, [false, true]])


func test_one_that_is_not_there_guards_nothing() -> void:
	for slot: int in [0, 1, 2]:
		server.set_defending(slot, true)
	await client.sign_in()
	assert_eq([formations.is_defending(-1), formations.is_defending(2)], [false, false])
	for slot: int in [-1, 2]:
		assert_eq((await formations.set_defending(slot, true)).reason, "UNKNOWN_FORMATION")
	assert_eq(_bodies(), [])


func test_what_a_game_does_with_the_garrison_changes_nothing() -> void:
	_let_guard(0, {"guard": 5})
	await client.sign_in()
	formations.garrison()["guard"] = 9
	assert_eq(formations.garrison(), {"guard": 5})
	assert_eq(formations.find(0), {"guard": 5})


## Without any answer, because the clock says it.
func test_follows_when_units_are_trained_and_a_perk_ends() -> void:
	server.add_perk("foreman", 10)
	server.add_training("guard", 4, 5)
	_let_guard(0, {"guard": 22})
	_let_guard(2, {"guard": 9})
	await client.sign_in()
	line.is_cut = true
	watch_signals(formations)
	assert_eq(formations.garrison(), {"guard": 20})

	clock.advance(5)
	assert_signal_emit_count(formations, "changed", 1)
	assert_eq(formations.garrison(), {"guard": 24})
	assert_true(formations.is_defending(2))
	clock.advance(5)
	assert_signal_emit_count(formations, "changed", 2)
	assert_eq(formations.garrison(), {"guard": 22})
	assert_false(formations.is_defending(2))


func test_follows_when_units_leave_and_come_home() -> void:
	_let_guard(0, {"guard": 30})
	await client.sign_in()
	assert_true((await client.marches.send_to_spawn("den", {"guard": 15})).ok)
	assert_eq(formations.garrison(), {"guard": 5})

	# Who comes home only the server knows, so they count when it has said so, like in the base.
	line.is_cut = true
	clock.advance(6)
	assert_eq([formations.garrison(), client.units_of("guard")], [{"guard": 5}, 5])
	line.is_cut = false
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_eq(
		[formations.garrison(), client.units_of("guard")], [{"guard": 19}, 19], "one has fallen"
	)


func test_the_wounded_do_not_defend() -> void:
	server.set_units("guard", 2)
	server.set_wounded("guard", 5)
	_let_guard(0, {"guard": 12})
	await client.sign_in()
	assert_eq(formations.garrison(), {"guard": 2})


## The server checks the army again. The client can say so before the order.
func test_a_unit_that_the_pack_has_lost_defends_and_can_not_be_changed() -> void:
	server.set_units("dragon", 2)
	_let_guard(0, {"dragon": 3, "guard": 1})
	await client.sign_in()
	assert_eq(formations.garrison(), {"dragon": 2, "guard": 1})
	var missing := formations.missing_for_change(0, formations.find(0))
	assert_eq(reasons(missing), ["UNKNOWN_UNIT"])
	for defends: bool in [false, true]:
		assert_eq((await formations.set_defending(0, defends)).reason, "UNKNOWN_UNIT")

	assert_true((await formations.set_army(0, {"guard": 1})).ok)
	assert_true(formations.is_defending(0))
	assert_true((await formations.set_defending(0, false)).ok)


func test_an_army_and_a_tick_right_after_each_other_both_stay() -> void:
	server.set_formation(1, {"guard": 1})
	await client.sign_in()
	line.seconds_back = 1
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	_start(formations.set_defending.bind(0, true))
	_start(formations.set_defending.bind(1, true))
	_start(formations.set_army.bind(1, _army({"guard": 6})))
	clock.advance(5)

	assert_eq(_reasons(), ["", "", "", ""])
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))
	assert_eq(_on_the_server(1), _body({"guard": 6}, true))


## The order ran, but its answer never came. The next one must not take it back.
func test_a_tick_whose_answer_got_lost_stays_with_the_next_army() -> void:
	server.set_formation(0, {"guard": 1})
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(30)

	assert_eq(_reasons(), [FourXResult.NO_ANSWER, ""])
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))
	assert_true(formations.is_defending(0))


func test_an_army_whose_answer_got_lost_stays_with_the_next_tick() -> void:
	server.set_formation(0, {"guard": 1})
	await client.sign_in()
	_lose_the_answer_to(formations.set_army.bind(0, _army({"guard": 5})))
	_start(formations.set_defending.bind(0, true))
	clock.advance(30)

	assert_eq(_reasons(), [FourXResult.NO_ANSWER, ""])
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))


## The second order is there already when the client gives up on the first.
func test_a_tick_whose_answer_got_lost_stays_with_an_army_that_waited() -> void:
	server.set_formation(0, {"guard": 1})
	await client.sign_in()
	line.lost_answers = 1
	_start(formations.set_defending.bind(0, true))
	line.is_cut = true
	clock.advance(20)
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(9)
	line.is_cut = false
	clock.advance(5)

	assert_eq(_reasons(), [FourXResult.NO_ANSWER, ""])
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))


## The order waits for the read that follows every failed order. There is none besides.
func test_a_lost_answer_costs_no_request_more() -> void:
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	line.sent.clear()
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(1)
	assert_eq(_sent(), ["GET base", "PUT 0"])


## The base is asked for already when the client gives up, because a job has ended.
func test_a_read_that_waits_is_enough_after_a_lost_answer() -> void:
	server.set_formation(0, {"guard": 1})
	server.add_training("guard", 1, 10)
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	line.sent.clear()
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(1)
	assert_eq(_sent(), ["GET base", "PUT 0"])
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))


## Only after an order like it whose answer got lost.
func test_an_order_waits_for_the_base_only_when_it_has_to() -> void:
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	clock.advance(20)
	line.seconds_back = 1
	line.sent.clear()
	_start(formations.set_army.bind(0, _army({"guard": 0})))
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(5)
	assert_eq(_sent(), ["PUT 0", "PUT 0", "GET base"])

	line.seconds_back = 0
	results.clear()
	_lose_the_answer_to(client.upgrade.bind("barracks"))
	line.sent.clear()
	_start(formations.set_army.bind(0, _army({"guard": 6})))
	clock.advance(1)
	assert_eq(_sent(), ["PUT 0", "GET base"])


## The server is there but fails, such as while it starts anew. Then the base can't be read at once.
func test_a_tick_stays_when_the_server_fails_for_a_while() -> void:
	server.set_formation(0, {"guard": 1})
	await client.sign_in()
	line.lost_answers = 1
	_start(formations.set_defending.bind(0, true))
	line.failing_path = "/formations/0"
	clock.advance(29)
	line.failing_path = _base_id()
	clock.advance(1)
	assert_eq(_sent()[-1], "GET base")

	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(3)
	assert_eq(_reasons(), ["HTTP_500"])
	line.failing_path = ""
	clock.advance(10)
	assert_eq(_reasons(), ["HTTP_500", ""])
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))


## A read that has failed for long is tried only now and then, but not while the player waits.
func test_an_order_does_not_wait_for_the_next_try_of_the_read() -> void:
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	line.failing_path = _base_id()
	clock.advance(65)
	line.failing_path = ""
	assert_true((await formations.set_army(0, {"guard": 5})).ok)
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))


## That read holds up nothing else. The answer to another order has the base too, and is as good.
func test_other_orders_go_on_when_the_base_can_not_be_read() -> void:
	server.set_formation(0, {"guard": 1})
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	line.silent_path = _base_id()
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(5)
	assert_eq(results.size(), 1)

	_start(client.upgrade.bind("barracks"))
	clock.advance(1)
	assert_eq(_reasons(), [FourXResult.NO_ANSWER, "", ""])
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))


## The screen asks for much after an outage, and the player waits for none of it.
func test_the_base_is_read_before_what_no_order_waits_for() -> void:
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	line.seconds_back = 1
	_ask_for_much()
	line.sent.clear()
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(10)
	assert_eq(_sent().slice(0, 2), ["GET base", "PUT 0"])
	assert_has(_sent(), "GET reports")


func test_the_base_is_read_first_for_an_order_that_waited_already() -> void:
	await client.sign_in()
	line.lost_answers = 1
	_start(formations.set_defending.bind(0, true))
	line.is_cut = true
	_ask_for_much()
	clock.advance(20)
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(9)
	line.is_cut = false
	line.seconds_back = 1
	line.sent.clear()
	clock.advance(10)
	assert_eq(_sent().slice(0, 2), ["GET base", "PUT 0"])
	assert_has(_sent(), "GET reports")


## Once no order waits for it any more, a base that can't be read holds up no other read.
func test_the_base_does_not_stay_before_everything_else() -> void:
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	line.silent_path = _base_id()
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(30)
	assert_eq(results.size(), 2)
	_ask_for_much()
	clock.advance(30)
	assert_true(client.quests.is_known())


## The same when the answer to another order has let it go on.
func test_the_base_does_not_stay_first_after_the_order_has_left() -> void:
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	line.silent_path = _base_id()
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	_start(client.upgrade.bind("barracks"))
	clock.advance(1)
	assert_eq(_reasons(), [FourXResult.NO_ANSWER, "", ""])
	_ask_for_much()
	clock.advance(30)
	assert_true(client.quests.is_known())
	assert_true(client.reports.is_known())


## A server inside the game answers at once, so the news comes before the order has left.
func test_nothing_is_sent_when_the_news_of_the_base_signs_the_player_out() -> void:
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	client.base_changed.connect(client.sign_out)
	line.sent.clear()
	assert_eq((await formations.set_army(0, {"guard": 5})).reason, FourXResult.NO_ANSWER)
	assert_eq(_bodies(), [])


## Nothing is written from an old base.
func test_an_order_ends_without_an_answer_when_the_base_can_not_be_read() -> void:
	server.set_formation(0, {"guard": 1})
	await client.sign_in()
	_lose_the_answer_to(formations.set_defending.bind(0, true))
	line.silent_path = _base_id()
	line.sent.clear()
	_start(formations.set_army.bind(0, _army({"guard": 5})))
	clock.advance(30)
	assert_eq(_reasons(), [FourXResult.NO_ANSWER, FourXResult.NO_ANSWER])
	assert_does_not_have(_sent(), "PUT 0")
	assert_eq(_on_the_server(0), _body({"guard": 1}, true))

	line.silent_path = ""
	assert_true((await formations.set_army(0, {"guard": 5})).ok)
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))


## The player is let in on one phone at a time, and coming in reads the base.
func test_a_tick_from_another_phone_stays() -> void:
	server.set_formation(0, {"guard": 1})
	await client.sign_in()
	var stored := sessions.find_session("line")
	stored.refresh_token = ""
	var own_sessions := sessions
	sessions = SessionMemory.new()
	sessions.save_session("line", stored)
	var other := make_client()
	sessions = own_sessions
	await other.sign_in()
	assert_true((await other.formations.set_defending(0, true)).ok)

	assert_eq((await formations.set_army(0, {"guard": 5})).reason, "SESSION_REVOKED")
	assert_eq(_on_the_server(0), _body({"guard": 1}, true))
	assert_true((await client.sign_in()).ok)
	assert_true((await formations.set_army(0, {"guard": 5})).ok)
	assert_eq(_on_the_server(0), _body({"guard": 5}, true))


## The perk ends while the orders wait, and is used again before the last of them leaves. The server
## has kept the formation, but the last base the client has read doesn't show it.
func test_a_tick_does_not_empty_a_formation_that_was_gone_for_a_while() -> void:
	server.add_perk("foreman", 5)
	server.set_formation(2, {"guard": 7})
	await client.sign_in()
	line.seconds_back = 6
	_start(client.upgrade.bind("barracks"))
	_start(client.upgrade.bind("storehouse"))
	_start(formations.set_defending.bind(2, true))
	clock.advance(8)
	server.add_perk("foreman", 60)
	clock.advance(12)

	assert_true(results[2].ok)
	assert_eq(_on_the_server(2), _body({"guard": 7}, true))


## Lets the order run and end without an answer. Then the server can be reached again, but the
## client has not read the base yet.
func _lose_the_answer_to(order: Callable) -> void:
	line.lost_answers = 1
	_start(order)
	line.is_cut = true
	clock.advance(30)
	assert_eq(_reasons(), [FourXResult.NO_ANSWER])
	line.is_cut = false


## Like a screen that shows several parts.
func _ask_for_much() -> void:
	client.quests.is_known()
	client.reports.is_known()
	client.store.is_known()
	client.daily_reward.is_known()
	clock.advance(0)


func _let_guard(slot: int, army: Dictionary[String, int]) -> void:
	server.set_formation(slot, army)
	server.set_defending(slot, true)


func _defending() -> Array:
	return range(formations.all().size()).map(formations.is_defending)


## Doesn't wait, so that the test can go on.
func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _reasons() -> Array:
	return results.map(func(result: FourXResult) -> String: return result.reason)


## Typed, because a call that is put off takes nothing else.
func _army(units: Dictionary[String, int]) -> Dictionary[String, int]:
	return units


func _body(army: Dictionary[String, int], defends: bool) -> Dictionary:
	return {"army": army, "defends": defends}


func _base_id() -> String:
	return sessions.find_session("line").base_id


## What was sent, in order, without the parts beside the base.
func _sent() -> Array[String]:
	var base_id := _base_id()
	var entries: Array[String] = []
	for request: RequestScript in line.sent:
		var target := request.path.get_file()
		if target != "vip":
			entries.append("%s %s" % [request.method, "base" if target == base_id else target])
	return entries


## What was sent to any formation.
func _bodies() -> Array:
	return (
		line
		. sent
		. filter(func(request: RequestScript) -> bool: return "/formations/" in request.path)
		. map(func(request: RequestScript) -> Variant: return request.body)
	)


func _on_the_server(slot: int) -> Dictionary:
	var view: Array = server._base_now().to_view().formations
	return view[slot]
