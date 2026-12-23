extends "scenario_test.gd"
## Line-ups that the player saves for marches.


func test_saves_line_ups_and_sends_one() -> void:
	await _start_with_guards(client, 4)
	assert_eq(client.formations.all(), [{}, {}])
	assert_true((await client.formations.set_army(0, {"guard": 3})).ok)
	assert_true((await client.formations.set_army(1, {"guard": 50, "carrier": 2})).ok)
	assert_eq(client.formations.all(), [{"guard": 3}, {"guard": 50, "carrier": 2}])
	assert_eq(client.formations.units_at_home_for(1), {"guard": 4})

	var army := client.formations.units_at_home_for(0)
	assert_true((await client.marches.send_to_spawn("den", army)).ok)
	assert_eq(client.formations.find(0), {"guard": 3})
	assert_eq(client.formations.units_at_home_for(0), {"guard": 1})
	await pass_time(6)
	assert_eq(finished().slice(-2), ["den won", "den home"])
	assert_eq(client.formations.units_at_home_for(0), {"guard": 3})

	assert_true((await client.formations.set_army(0, {})).ok)
	assert_eq(client.formations.all(), [{}, {"guard": 50, "carrier": 2}])


func test_two_changes_right_after_each_other_both_stay() -> void:
	await client.sign_in()
	start(client.formations.set_army.bind(0, _army({"guard": 1})))
	start(client.formations.set_army.bind(1, _army({"guard": 2})))
	start(client.formations.set_army.bind(0, _army({"carrier": 3})))
	await until_answered()
	assert_eq(results.map(func(result: FourXResult) -> bool: return result.ok), [true, true, true])
	assert_eq(client.formations.all(), [{"carrier": 3}, {"guard": 2}])


func test_a_change_leaves_alone_who_guards_the_base() -> void:
	await client.sign_in()
	await _put("0", {"army": {"guard": 1}, "defends": true})
	assert_true((await client.formations.set_army(0, {"guard": 2})).ok)
	assert_true((await client.formations.set_army(1, {"guard": 3})).ok)
	assert_true((await client.formations.set_army(0, {})).ok)
	var defending := client._keeper.state.formations().map(
		func(formation: RefCounted) -> bool: return formation.get("defends")
	)
	assert_eq(defending, [true, false])


func test_a_lost_answer_changes_nothing() -> void:
	await client.sign_in()
	# The read of the VIP level leaves right after signing in.
	await until_answered()
	line.lost_answers = 1
	start(client.formations.set_army.bind(0, _army({"guard": 2})))
	await pass_time(2)
	assert_true(results[0].ok)
	assert_eq(line.sent_to("/formations/0").size(), 2)
	assert_eq(client.formations.find(0), {"guard": 2})


## The perk works for a minute and gives a third one.
func test_one_that_a_perk_gave_comes_back_with_the_next_perk() -> void:
	await _start_with_items()
	await client.use_item("foreman")
	assert_true((await client.formations.set_army(2, {"guard": 7})).ok)
	await pass_time(60)
	assert_eq(client.formations.all(), [{}, {}])
	assert_eq(reasons(client.formations.missing_for_change(2, {})), ["UNKNOWN_FORMATION"])
	assert_eq(await _put("2", {"army": {}, "defends": false}), "UNKNOWN_FORMATION")

	await client.use_item("foreman")
	assert_eq(client.formations.all(), [{}, {}, {"guard": 7}])


## The engine's docs say that it is kept, but its code writes down only those the base has now.
func test_one_that_a_perk_gave_is_forgotten_when_another_is_saved() -> void:
	await _start_with_items()
	await client.use_item("foreman")
	await client.formations.set_army(2, {"guard": 7})
	await pass_time(60)
	assert_true((await client.formations.set_army(0, {"guard": 1})).ok)

	await client.use_item("foreman")
	assert_eq(client.formations.all(), [{"guard": 1}, {}, {}])


func test_a_role_gives_another_one() -> void:
	await client.sign_in()
	await client.formations.set_army(1, {"guard": 2})
	await client.choose_role("mason")
	assert_eq(client.formations.all(), [{}, {"guard": 2}, {}])
	assert_true((await client.formations.set_army(2, {"guard": 3})).ok)


func test_the_size_of_a_march_only_counts_when_it_is_sent() -> void:
	await _start_with_guards(client, 9)
	await client.research("logistics")
	await pass_time(10)
	assert_eq(client.marches.size_limit(), 6)
	assert_true((await client.formations.set_army(0, {"guard": 500})).ok)

	var army := client.formations.units_at_home_for(0)
	assert_eq(army, {"guard": 9})
	assert_eq(reasons(client.marches.missing_for_spawn("den", army)), ["MARCH_SIZE_EXCEEDED"])
	var result := await client.marches.send_to_spawn("den", army)
	assert_eq(result.reason, "MARCH_SIZE_EXCEEDED")


func test_refuses_a_line_up_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _expect_refused_army({"dragon": 0}, "UNKNOWN_UNIT")
	await _expect_refused_army({"guard": 0}, "INVALID_COUNT")
	await _expect_refused_army({"guard": -1, "zebra": 1}, "INVALID_COUNT")
	await _expect_refused_army({"archer": 0}, "INVALID_COUNT")
	await _expect_refused_army({"archer": 1, "guard": 0}, "UNIT_CANNOT_FIGHT")
	assert_eq(client.formations.all(), [{}, {}])


## The client doesn't ask for these, so here the server is asked itself.
func test_refuses_a_formation_that_is_not_there() -> void:
	await client.sign_in()
	for slot: int in [-1, 2]:
		var missing := client.formations.missing_for_change(slot, {"dragon": 1})
		assert_eq(reasons(missing), ["UNKNOWN_FORMATION", "UNKNOWN_UNIT"])
		var refusal := await _put(str(slot), {"army": {"dragon": 1}, "defends": false})
		assert_eq(refusal, "UNKNOWN_FORMATION")
	for slot: String in ["first", "0.5"]:
		assert_eq(await _put(slot, {"army": {"dragon": 1}, "defends": false}), "BAD_REQUEST")


func test_takes_only_a_whole_formation() -> void:
	await client.sign_in()
	assert_eq(await _put("0", {"army": {"guard": 1}}), "BAD_REQUEST")
	assert_eq(await _put("0", {"defends": true}), "BAD_REQUEST")
	assert_eq(await _put("9", {"army": {"guard": 1}}), "BAD_REQUEST")
	assert_eq(client.formations.all(), [{}, {}])


func _expect_refused_army(army: Dictionary[String, int], reason: String) -> void:
	var missing := client.formations.missing_for_change(0, army)
	assert_eq(reasons(missing)[0], reason)
	assert_eq((await client.formations.set_army(0, army)).reason, reason)
	await until_answered()


## Sends what a game can't, and gives the reason of the refusal.
func _put(slot: String, formation: Dictionary) -> String:
	var path := "formations/%s" % slot
	var result := await client._keeper.give_order(path, formation, null, RequestScript.PUT)
	await until_answered()
	return result.reason


## Typed, because a call that is put off takes nothing else.
func _army(units: Dictionary[String, int]) -> Dictionary[String, int]:
	return units
