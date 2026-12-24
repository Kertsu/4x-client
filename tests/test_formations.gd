extends "support/client_test.gd"
## Formations as a game sees them: asking, saving, sending and listening.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

var formations: FourXFormations
## How often the part said that something is new.
var changes: int
var results: Array[FourXResult]


func before_each() -> void:
	super()
	formations = client.formations
	changes = 0
	formations.changed.connect(func() -> void: changes += 1)
	results = []
	server.set_units("guard", 20)


func test_knows_nothing_before_signing_in() -> void:
	assert_false(formations.is_known())
	assert_eq(formations.all(), [])
	assert_eq([formations.find(0), formations.units_at_home_for(0)], [{}, {}])
	assert_eq(reasons(formations.missing_for_change(0, {})), ["NOT_SIGNED_IN"])
	assert_eq((await formations.set_army(0, {})).reason, "NOT_SIGNED_IN")
	assert_eq(line.sent.size(), 0)


## The base has it all, so nothing has to be read first.
func test_is_known_as_soon_as_the_player_is_in() -> void:
	server.set_formation(1, {"guard": 4})
	await client.sign_in()
	assert_true(formations.is_known())
	assert_eq(changes, 1)
	var sent := line.sent.size()
	assert_eq(formations.all(), [{}, {"guard": 4}])
	assert_eq(line.sent.size(), sent)


func test_saves_a_line_up() -> void:
	await client.sign_in()
	changes = 0
	assert_true((await formations.set_army(1, {"guard": 30, "carrier": 2})).ok)
	assert_eq(formations.all(), [{}, {"guard": 30, "carrier": 2}])
	assert_eq(formations.find(1), {"guard": 30, "carrier": 2})
	assert_eq(formations.units_at_home_for(1), {"guard": 20})
	assert_eq(changes, 1)
	assert_eq(client.units_of("guard"), 20, "nobody has gone anywhere")

	assert_true((await formations.set_army(1, {})).ok)
	assert_eq(formations.all(), [{}, {}])


func test_one_that_is_not_there_is_empty() -> void:
	server.set_formation(1, {"guard": 4})
	await client.sign_in()
	assert_eq([formations.find(-1), formations.find(2)], [{}, {}])
	assert_eq(formations.units_at_home_for(-1), {})


func test_what_a_game_does_with_an_answer_changes_nothing() -> void:
	server.set_formation(0, {"guard": 4})
	await client.sign_in()
	formations.find(0)["guard"] = 9
	var armies := formations.all()
	armies[0]["guard"] = 9
	armies.clear()
	formations.units_at_home_for(0)["guard"] = 9

	assert_eq(formations.all(), [{"guard": 4}, {}])
	assert_eq(formations.units_at_home_for(0), {"guard": 4})


## A game may use the same dictionary for the next one, also while the order is still sent.
func test_an_order_stays_as_it_was_given() -> void:
	await client.sign_in()
	line.lost_answers = 1
	var army: Dictionary[String, int] = {"guard": 4}
	_save_later(0, army)
	army["guard"] = 9
	clock.advance(2)

	assert_eq(_bodies(), [_body({"guard": 4}, false), _body({"guard": 4}, false)])
	assert_eq(line.sent_to("/formations/0")[0].method, RequestScript.PUT)
	assert_eq(formations.find(0), {"guard": 4})


func test_a_change_leaves_alone_who_guards_the_base() -> void:
	await client.sign_in()
	await _tick(0, {"guard": 4})
	assert_true((await formations.set_army(0, {"guard": 5})).ok)
	assert_true((await formations.set_army(1, {"guard": 6})).ok)

	assert_eq(_bodies().slice(1), [_body({"guard": 5}, true), _body({"guard": 6}, false)])
	assert_eq(_on_the_server(0), {"army": {"guard": 5}, "defends": true})


## The second leaves when the first is answered, and goes by that answer.
func test_a_change_goes_by_the_answer_to_the_order_before_it() -> void:
	await client.sign_in()
	line.seconds_back = 1
	@warning_ignore("missing_await")
	_tick(0, {"guard": 4})
	_save_later(0, {"guard": 5})
	_save_later(0, {"guard": 6})
	clock.advance(4)

	assert_eq(
		_bodies(), [_body({"guard": 4}, true), _body({"guard": 5}, true), _body({"guard": 6}, true)]
	)
	assert_eq(_on_the_server(0), {"army": {"guard": 6}, "defends": true})


## Whatever was learned since the order was first sent, it is the same order.
func test_a_change_that_is_sent_again_says_the_same() -> void:
	await client.sign_in()
	line.lost_answers = 1
	_save_later(0, {"guard": 5})
	client._keeper.state.formations()[0].defends = true
	clock.advance(2)

	assert_eq(_bodies(), [_body({"guard": 5}, false), _body({"guard": 5}, false)])
	assert_true(results[0].ok)


func test_two_changes_right_after_each_other_both_stay() -> void:
	await client.sign_in()
	line.seconds_back = 1
	_save_later(0, {"guard": 5})
	_save_later(1, {"guard": 6})
	clock.advance(3)

	assert_eq(results.map(func(result: FourXResult) -> bool: return result.ok), [true, true])
	assert_eq(formations.all(), [{"guard": 5}, {"guard": 6}])


func test_a_change_ends_when_the_player_signs_out() -> void:
	await client.sign_in()
	line.seconds_back = 1
	_save_later(0, {"guard": 5})
	_save_later(0, {"guard": 6})
	client.sign_out()
	clock.advance(3)

	assert_eq(results.map(_reason_of), [FourXResult.NO_ANSWER, FourXResult.NO_ANSWER])
	assert_eq(_bodies().size(), 1)
	assert_eq(formations.all(), [])


## The client knows when a perk ends, also without a connection. Its alarm says so.
func test_the_last_one_goes_with_a_perk_and_comes_back_with_the_next() -> void:
	server.add_perk("foreman", 5)
	server.set_formation(2, {"guard": 7})
	server.set_items("foreman", 1)
	await client.sign_in()
	assert_eq(formations.all(), [{}, {}, {"guard": 7}])

	line.is_cut = true
	changes = 0
	clock.advance(5)
	assert_eq(changes, 1)
	assert_eq(formations.all(), [{}, {}])
	assert_eq(formations.find(2), {})
	assert_eq(reasons(formations.missing_for_change(2, {})), ["UNKNOWN_FORMATION"])

	line.is_cut = false
	assert_true((await client.use_item("foreman")).ok)
	assert_eq(formations.all(), [{}, {}, {"guard": 7}])


## Who is in one that has just come, only the server can say. An empty one would look as if the
## player had saved nothing.
func test_never_shows_one_that_the_client_has_not_read() -> void:
	server.set_formation(2, {"guard": 7})
	await client.sign_in()
	line.is_cut = true
	server.set_role("mason")
	assert_eq(formations.all(), [{}, {}])
	assert_eq(formations.all().size(), client.marches.limit())

	line.is_cut = false
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_eq(formations.all(), [{}, {}, {"guard": 7}])


## The order would have to say whether it guards the base, and the client doesn't know that.
func test_does_not_overwrite_one_that_the_client_has_not_read() -> void:
	await client.sign_in()
	server.set_role("mason")
	for slot: int in [2, -1]:
		assert_eq(reasons(formations.missing_for_change(slot, {})), ["UNKNOWN_FORMATION"])
		assert_eq((await formations.set_army(slot, {"guard": 1})).reason, "UNKNOWN_FORMATION")
	assert_eq(_bodies(), [])


## The perk ends while the first two are on their way, so the third has gone when its order leaves.
func test_a_formation_can_go_while_its_order_waits() -> void:
	server.add_perk("foreman", 5)
	await client.sign_in()
	line.seconds_back = 6
	for slot: int in [0, 0, 2, 1]:
		_save_later(slot, {"guard": 4})
	clock.advance(60)
	assert_eq(results.map(_reason_of), ["", "", "UNKNOWN_FORMATION", ""])
	assert_eq(formations.all(), [{"guard": 4}, {"guard": 4}])


## The server has the last word: the perk can have been used again without the client knowing.
func test_asks_the_server_about_one_whose_perk_has_ended_here() -> void:
	server.add_perk("foreman", 5)
	await client.sign_in()
	line.is_cut = true
	clock.advance(5)
	server.add_perk("foreman", 60)
	line.is_cut = false
	assert_eq(reasons(formations.missing_for_change(2, {})), ["UNKNOWN_FORMATION"])
	assert_true((await formations.set_army(2, {"guard": 1})).ok)
	assert_eq(formations.all(), [{}, {}, {"guard": 1}])


func test_shows_a_unit_that_the_pack_has_lost() -> void:
	server.set_formation(0, {"dragon": 3, "guard": 2})
	server.set_units("dragon", 9)
	await client.sign_in()
	assert_eq(formations.find(0), {"dragon": 3, "guard": 2})
	assert_eq(formations.units_at_home_for(0), {"guard": 2})
	var missing := formations.missing_for_change(0, formations.find(0))
	assert_eq(reasons(missing), ["UNKNOWN_UNIT"])
	assert_eq((await formations.set_army(0, formations.find(0))).reason, "UNKNOWN_UNIT")


## Whom to leave behind is for the player to say.
func test_what_is_at_home_can_be_more_than_one_march_may_have() -> void:
	server.set_research("logistics", 1)
	server.set_formation(0, {"guard": 15})
	await client.sign_in()
	assert_eq(client.marches.size_limit(), 6)
	assert_eq(formations.missing_for_change(0, {"guard": 15}), [])
	var army := formations.units_at_home_for(0)
	assert_eq(army, {"guard": 15})
	assert_eq(reasons(client.marches.missing_for_spawn("den", army)), ["MARCH_SIZE_EXCEEDED"])


func test_units_on_a_march_are_not_at_home() -> void:
	server.set_formation(0, {"guard": 15})
	await client.sign_in()
	assert_true((await client.marches.send_to_spawn("den", formations.units_at_home_for(0))).ok)
	assert_eq(formations.units_at_home_for(0), {"guard": 5})
	assert_eq(formations.find(0), {"guard": 15})
	clock.advance(6)
	assert_eq(formations.units_at_home_for(0), {"guard": 15})


func test_a_freed_client_leaves_no_part_behind() -> void:
	await client.sign_in()
	await formations.set_army(0, {"guard": 1})
	var held: WeakRef = weakref(formations)
	formations = null
	client.free()
	assert_true(held.get_ref() == null)


## Saves an army and that it guards the base with one order, which a game can't do.
func _tick(slot: int, army: Dictionary[String, int]) -> void:
	var path := "formations/%d" % slot
	await client._keeper.give_order(path, _body(army, true), null, RequestScript.PUT)


## Doesn't wait, so that the test can go on.
func _save_later(slot: int, army: Dictionary[String, int]) -> void:
	@warning_ignore("missing_await")
	_save(slot, army)


func _save(slot: int, army: Dictionary[String, int]) -> void:
	results.append(await formations.set_army(slot, army))


func _reason_of(result: FourXResult) -> String:
	return result.reason


func _body(army: Dictionary[String, int], defends: bool) -> Dictionary:
	return {"army": army, "defends": defends}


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
