extends "scenario_test.gd"
## Marches to the nodes on the map, by one player at a time.
##
## The way to the meadow takes 2 seconds from either of the two places for a base, and to the quarry
## 4. The meadow has 40 food and the quarry 500 planks, and both give one a second. A guard carries
## 5.

const MEADOW := Rect2i(1, 1, 1, 1)
const QUARRY := Rect2i(4, 4, 1, 1)


func test_carries_home_all_it_can() -> void:
	await _start_with_guards(client, 5)
	assert_eq(client.marches.capacity_of({"guard": 5}), 25)
	assert_true((await client.marches.send_to_node("quarry", {"guard": 5})).ok)
	var march := client.marches.all()[0]
	assert_eq([march.node_id, march.resource_id, march.spawn_id], ["quarry", "planks", ""])
	assert_eq([march.phase, client.units_of("guard")], [FourXMarch.OUTBOUND, 0])
	assert_eq(client.marches.time_left(march), 4.0)

	await pass_time(4)
	assert_eq(finished().slice(-1), ["quarry gathering"])
	assert_eq(client.marches.all()[0].phase, FourXMarch.GATHERING)
	assert_eq([client.marches.gathered_by(march), client.marches.time_left(march)], [0, 25.0])
	await _look_at(client, QUARRY)
	assert_eq(client.map.nodes_in(QUARRY)[0].occupied_by, _base_id())

	await pass_time(9.5)
	assert_eq(client.marches.gathered_by(march), 10)
	assert_eq(client.map.nodes_in(QUARRY)[0].left, 500, "it leaves with all of it at once")
	await pass_time(15)
	assert_eq(finished().slice(-1), ["quarry gathered 25"])
	assert_eq(client.marches.all()[0].phase, FourXMarch.RETURNING)
	assert_eq([client.marches.gathered_by(march), client.marches.time_left(march)], [25, 4.0])
	assert_eq(client.amount_of("planks"), 0)
	await _look_at(client, QUARRY)
	var quarry := client.map.nodes_in(QUARRY)[0]
	assert_eq([quarry.left, quarry.occupied_by], [475, ""])

	await pass_time(4)
	assert_eq(finished().slice(-3), ["quarry gathering", "quarry gathered 25", "quarry home"])
	assert_eq([client.units_of("guard"), client.amount_of("planks")], [5, 25])


func test_a_node_runs_dry_and_fills_up_again() -> void:
	await _start_with_guards(client, 10)
	await client.marches.send_to_node("meadow", {"guard": 9})
	await pass_time(41)
	assert_eq(client.marches.gathered_by(client.marches.all()[0]), 39)
	await client.marches.send_to_node("meadow", {"guard": 1})
	await pass_time(1)
	assert_eq(finished().slice(-1), ["meadow gathered 40"], "and not the 45 it could carry")
	await _look_at(client, MEADOW)
	var meadow := client.map.nodes_in(MEADOW)[0]
	assert_eq([meadow.left, meadow.occupied_by], [0, ""])
	assert_between(meadow.seconds_until_full, 59.0, 60.0)

	# The other one comes a second later. It turns around at once, and never gathered.
	await pass_time(3)
	var expected := ["meadow no-target", "meadow home", "meadow home"]
	assert_eq(finished().slice(-3), expected)
	assert_eq(client.units_of("guard"), 10)

	# The node is full to the second. Whoever arrives then finds everything.
	await pass_time(54.5)
	await client.marches.send_to_node("meadow", {"guard": 10})
	await pass_time(2)
	assert_eq(finished().slice(-1), ["meadow gathering"])
	await _look_at(client, MEADOW)
	assert_eq(client.map.nodes_in(MEADOW)[0].left, 40)


## Nobody has been there since, so the engine only says when it was full again.
func test_a_node_is_full_again_although_nobody_comes() -> void:
	await _start_with_guards(client, 8)
	await client.marches.send_to_node("meadow", {"guard": 8})
	await pass_time(120)
	await _look_at(client, MEADOW)
	var meadow := client.map.nodes_in(MEADOW)[0]
	assert_eq([meadow.left, meadow.seconds_until_full], [40, 0.0])


func test_is_called_back_while_it_gathers() -> void:
	await _start_with_guards(client, 4)
	await client.marches.send_to_node("quarry", {"guard": 4})
	await pass_time(11.9)
	var march := client.marches.all()[0]
	assert_eq(client.marches.gathered_by(march), 7)
	assert_true((await client.marches.recall(march)).ok)
	assert_eq(finished().slice(-1), ["quarry gathered 7"])
	march = client.marches.all()[0]
	assert_eq([march.phase, march.outcome], [FourXMarch.RETURNING, FourXMarch.GATHERED])
	assert_eq(client.marches.time_left(march), 4.0, "the whole way")
	assert_eq((await client.marches.recall(march)).reason, "MARCH_NOT_RECALLABLE")
	await until_answered()
	await _look_at(client, QUARRY)
	assert_eq(client.map.nodes_in(QUARRY)[0].left, 493)

	await pass_time(4)
	assert_eq(finished().slice(-1), ["quarry home"])
	assert_eq([client.units_of("guard"), client.amount_of("planks")], [4, 7])


func test_is_called_back_as_soon_as_it_is_there() -> void:
	await _start_with_guards(client, 1)
	await client.marches.send_to_node("meadow", {"guard": 1})
	await pass_time(2)
	assert_true((await client.marches.recall(client.marches.all()[0])).ok)
	assert_eq(finished().slice(-2), ["meadow gathering", "meadow gathered 0"])
	assert_eq(client.marches.time_left(client.marches.all()[0]), 2.0)
	await pass_time(2)
	assert_eq(finished().slice(-1), ["meadow home"])


func test_is_called_back_on_its_way() -> void:
	await _start_with_guards(client, 1)
	await client.marches.send_to_node("quarry", {"guard": 1})
	await pass_time(1)
	assert_true((await client.marches.recall(client.marches.all()[0])).ok)
	await pass_time(5)
	assert_eq(finished().slice(-1), ["quarry home"])
	assert_does_not_have(finished(), "quarry gathering")
	assert_does_not_have(finished(), "quarry gathered 0")
	await _look_at(client, QUARRY)
	assert_eq(client.map.nodes_in(QUARRY)[0].occupied_by, "")


func test_can_not_be_called_back_after_it_left() -> void:
	await _start_with_guards(client, 1)
	await client.marches.send_to_node("meadow", {"guard": 1})
	await pass_time(8)
	var march := client.marches.all()[0]
	assert_eq((await client.marches.recall(march)).reason, "MARCH_NOT_RECALLABLE")
	await until_answered()
	await pass_time(1)
	assert_eq(finished().slice(-2), ["meadow gathered 5", "meadow home"])


func test_the_second_march_finds_the_node_taken() -> void:
	await _start_with_guards(client, 4)
	await client.marches.send_to_node("meadow", {"guard": 3})
	await pass_time(1)
	await client.marches.send_to_node("meadow", {"guard": 1})
	await pass_time(2)
	assert_eq(finished().slice(-2), ["meadow gathering", "meadow occupied"])
	var late := client.marches.all()[1]
	assert_eq([late.phase, client.marches.gathered_by(late)], [FourXMarch.RETURNING, 0])
	await pass_time(16)
	assert_eq(finished().slice(-3), ["meadow home", "meadow gathered 15", "meadow home"])
	assert_eq(client.units_of("guard"), 4)


## A raider's units carry 10 % more: 11 for two guards. But these left before.
func test_a_role_that_comes_later_changes_nothing() -> void:
	await _start_with_guards(client, 4)
	await client.marches.send_to_node("quarry", {"guard": 2})
	await client.choose_role("raider")
	assert_eq(client.marches.capacity_of({"guard": 2}), 11)
	await pass_time(14)
	assert_eq(finished().slice(-1), ["quarry gathered 10"])
	await client.marches.send_to_node("quarry", {"guard": 2})
	await pass_time(15)
	assert_eq(finished().slice(-1), ["quarry gathered 11"])
	await pass_time(4)
	assert_eq(client.amount_of("planks"), 21)


func test_a_lost_answer_changes_nothing() -> void:
	await _start_with_guards(client, 4)
	line.lost_answers = 1
	var army: Dictionary[String, int] = {"guard": 2}
	start(client.marches.send_to_node.bind("quarry", army))
	await pass_time(10)
	assert_true(results[0].ok)
	assert_eq([client.marches.all().size(), client.units_of("guard")], [1, 2])

	line.lost_answers = 1
	start(client.marches.recall.bind(client.marches.all()[0]))
	await pass_time(3)
	assert_true(results[1].ok)
	assert_eq(line.sent_to("/recall").size(), 2)
	await pass_time(10)
	assert_eq(finished().slice(-3), ["quarry gathering", "quarry gathered 6", "quarry home"])
	assert_eq(client.amount_of("planks"), 6)


func test_tells_all_of_it_once_after_a_sleep() -> void:
	await _start_with_guards(client, 2)
	await client.marches.send_to_node("quarry", {"guard": 2})
	clock.sleep(600)
	skip(600)
	await pass_time(5)
	assert_eq(finished().slice(-3), ["quarry gathering", "quarry gathered 10", "quarry home"])
	await pass_time(70)
	assert_eq(finished().count("quarry home"), 1)


func test_goes_on_after_a_restart() -> void:
	await _start_with_guards(client, 2)
	await client.marches.send_to_node("quarry", {"guard": 2})
	await pass_time(9)
	news.clear()
	restart()
	await client.sign_in()
	assert_eq(finished(), [])
	assert_eq(client.marches.gathered_by(client.marches.all()[0]), 5)
	await pass_time(9)
	assert_eq(finished(), ["quarry gathered 10", "quarry home"])


## The store is full, so nothing comes in. The report says so, and also what was gathered.
func test_a_full_store_takes_less() -> void:
	await _start_with_guards(client, 1)
	await pass_time(1000)
	await client.marches.send_to_node("meadow", {"guard": 1})
	await pass_time(9)
	assert_eq(client.amount_of("food"), 1000)
	var report := await _last_report()
	assert_false(report is FourXMarchReport)
	assert_eq(report.kind, "march.gathered")
	assert_eq([report.payload["nodeId"], report.payload["reward"]], ["meadow", {"food": 0.0}])
	var result: Dictionary = report.payload["result"]
	assert_eq([result["gathered"]], [{"food": 5.0}])


func test_refuses_a_march_for_the_reason_the_client_gives() -> void:
	await _start_with_guards(client, 9)
	await _expect_refused_march("den", {"guard": 1}, "UNKNOWN_NODE")
	await _expect_refused_march("meadow", {}, "INVALID_COUNT")
	await _expect_refused_march("meadow", {"guard": 0}, "INVALID_COUNT")
	await _expect_refused_march("meadow", {"dragon": 1}, "UNKNOWN_UNIT")
	await _expect_refused_march("meadow", {"guard": 1, "archer": 1}, "UNIT_CANNOT_FIGHT")
	await _expect_refused_march("meadow", {"guard": 10}, "INSUFFICIENT_UNITS")
	await client.research("logistics")
	await pass_time(10)
	await _expect_refused_march("meadow", {"guard": 7}, "MARCH_SIZE_EXCEEDED")
	await client.marches.send_to_node("quarry", {"guard": 1})
	await pass_time(1)
	await client.marches.send_to_spawn("den", {"guard": 1})
	await _expect_refused_march("meadow", {"guard": 1}, "MARCH_LIMIT_REACHED")


## The first one is long gone when the second arrives, and nobody has looked in between.
func test_two_players_one_after_the_other() -> void:
	var other := join()
	await _start_with_guards(client, 3)
	await _start_with_guards(other.client, 9)
	await client.marches.send_to_node("meadow", {"guard": 3})
	line.is_cut = true
	await pass_time(20)
	await other.client.marches.send_to_node("meadow", {"guard": 9})
	await pass_time(27)
	assert_eq(finished(other.news).slice(-1), ["meadow gathered 25"])
	assert_does_not_have(finished(), "meadow gathered 15")

	line.is_cut = false
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await pass_time(3)
	assert_eq(finished().slice(-2), ["meadow gathered 15", "meadow home"])


func _last_report() -> FourXReport:
	client.reports.all()
	await pass_time(0.5)
	return client.reports.all()[0]


func _base_id() -> String:
	return sessions.find_session("line").base_id


## The server refuses for the first thing that the client said was missing.
func _expect_refused_march(node_id: String, army: Dictionary[String, int], reason: String) -> void:
	var missing := client.marches.missing_for_node(node_id, army)
	var result := await client.marches.send_to_node(node_id, army)
	assert_eq(result.reason, reason)
	assert_eq(reasons(missing)[0], reason)
	await until_answered()


## The nodes are on the diagonal, like everything the marches are about.
func _look_at(player: FourXClient, area: Rect2i) -> void:
	player.map.is_known(area)
	await pass_time(0.5)
