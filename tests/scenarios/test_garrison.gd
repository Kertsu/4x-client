extends "scenario_test.gd"
## Formations that guard the base, and who would defend it. Nobody can attack yet, so the engine's
## garrison is in no answer. What it is worked out from is.


func test_the_garrison_follows_the_units() -> void:
	await _start_with_guards(client, 4)
	assert_true((await client.formations.set_army(0, {"guard": 3})).ok)
	assert_true((await client.formations.set_army(1, {"guard": 3})).ok)
	assert_eq([client.formations.garrison(), _defending()], [{}, [false, false]])
	assert_true((await client.formations.set_defending(1, true)).ok)
	assert_eq([client.formations.garrison(), _defending()], [{"guard": 3}, [false, true]])
	assert_true((await client.formations.set_defending(0, true)).ok)
	assert_eq(client.formations.garrison(), {"guard": 4})

	assert_true((await client.marches.send_to_spawn("den", {"guard": 3})).ok)
	assert_eq(client.formations.garrison(), {"guard": 1})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["den won", "den home"])
	assert_eq(client.formations.garrison(), {"guard": 3}, "one has fallen")
	assert_true((await client.train("guard", 1)).ok)
	await pass_time(5)
	assert_eq(client.formations.garrison(), {"guard": 4})

	assert_true((await client.formations.set_defending(0, false)).ok)
	assert_eq(client.formations.garrison(), {"guard": 3})
	assert_eq(client.formations.all(), [{"guard": 3}, {"guard": 3}])


func test_an_empty_formation_can_guard_the_base() -> void:
	await client.sign_in()
	assert_true((await client.formations.set_defending(0, true)).ok)
	assert_eq([client.formations.garrison(), _defending()], [{}, [true, false]])


func test_an_army_and_a_tick_right_after_each_other_both_stay() -> void:
	await client.sign_in()
	start(client.formations.set_army.bind(0, _army({"guard": 1})))
	start(client.formations.set_defending.bind(0, true))
	start(client.formations.set_defending.bind(1, true))
	start(client.formations.set_army.bind(1, _army({"guard": 2})))
	await until_answered()
	assert_eq(results.map(_is_ok), [true, true, true, true])
	assert_eq(client.formations.all(), [{"guard": 1}, {"guard": 2}])
	assert_eq(_defending(), [true, true])


## No answer comes for so long that the client gives up.
func test_a_tick_whose_answer_got_lost_stays_with_the_next_army() -> void:
	await client.sign_in()
	await client.formations.set_army(0, {"guard": 1})
	await _lose_the_answer_to(client.formations.set_defending.bind(0, true))
	start(client.formations.set_army.bind(0, _army({"guard": 2})))
	await pass_time(30)
	assert_eq(results.map(_is_ok), [false, true])
	assert_eq([client.formations.find(0), _defending()], [{"guard": 2}, [true, false]])


func test_an_army_whose_answer_got_lost_stays_with_the_next_tick() -> void:
	await client.sign_in()
	await client.formations.set_army(0, {"guard": 1})
	await _lose_the_answer_to(client.formations.set_army.bind(0, _army({"guard": 2})))
	start(client.formations.set_defending.bind(0, true))
	await pass_time(30)
	assert_eq(results.map(_is_ok), [false, true])
	assert_eq([client.formations.find(0), _defending()], [{"guard": 2}, [true, false]])


func test_a_tick_from_another_phone_stays() -> void:
	await client.sign_in()
	await until_answered()
	var other := make_other_phone()
	await other.sign_in()
	assert_true((await other.formations.set_defending(0, true)).ok)

	var result := await client.formations.set_army(0, {"guard": 2})
	assert_eq(result.reason, "SESSION_REVOKED")
	await until_answered()
	assert_true((await client.sign_in()).ok)
	assert_true((await client.formations.set_army(0, {"guard": 2})).ok)
	assert_eq([client.formations.find(0), _defending()], [{"guard": 2}, [true, false]])


## The perk works for a minute and gives a third one.
func test_one_that_goes_with_a_perk_guards_again_with_the_next() -> void:
	await _start_with_items()
	await client.use_item("foreman")
	assert_true((await client.formations.set_defending(2, true)).ok)
	assert_eq(_defending(), [false, false, true])
	await pass_time(60)
	assert_eq(_defending(), [false, false])
	assert_false(client.formations.is_defending(2))

	await client.use_item("foreman")
	assert_eq(_defending(), [false, false, true])


## The order runs and ends without an answer. Then the server can be reached again, but the client
## has not read the base yet.
func _lose_the_answer_to(order: Callable) -> void:
	await until_answered()
	line.lost_answers = 1
	start(order)
	await until_answered()
	line.is_cut = true
	await pass_time(30)
	line.is_cut = false


func _defending() -> Array:
	return range(client.formations.all().size()).map(client.formations.is_defending)


func _is_ok(result: FourXResult) -> bool:
	return result.ok


## Typed, because a call that is put off takes nothing else.
func _army(units: Dictionary[String, int]) -> Dictionary[String, int]:
	return units
