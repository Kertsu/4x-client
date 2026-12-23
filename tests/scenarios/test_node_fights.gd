extends "scenario_test.gd"
## Two players who want the same node. They play with a pack of their own.
##
## The way to the meadow takes 3 seconds from either of the two places for a base, and to the pond
## 2. The meadow has 500 food and gives one a second, the pond has 20 and gives two. The hill only
## keeps a third base off the map. A piece of the map is so small that no base is on that of the
## nodes. A guard carries 5 and falls to another guard, so of 12 guards against 4 there are 8 left.
## A wall falls to nobody.

const NODES := Rect2i(0, 0, 2, 2)

var other: OtherPlayer


func pack_folder() -> String:
	return "res://tests/content_with_fights"


func test_the_stronger_march_takes_the_node() -> void:
	await _start({"guard": 8}, {"guard": 10})
	await client.marches.send_to_node("meadow", {"guard": 8})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 10})
	await pass_time(3)
	assert_eq(finished(other.news).slice(-1), ["meadow gathering"])
	var winner := other.client.marches.all()[0]
	assert_eq([winner.outcome, winner.losses], ["", {}], "nobody says that it had to fight")
	assert_eq(other.client.marches.time_left(winner), 10.0, "for the two that are left")

	await pass_time(10)
	assert_eq(finished(other.news).slice(-1), ["meadow gathered 10"])
	assert_eq(other.client.marches.all()[0].losses, {"guard": 8})
	assert_eq(finished().slice(-1), ["meadow gathering"], "nobody has told the client")

	# It looks half a minute after the arrival. By then the march is long over.
	await pass_time(15)
	assert_eq(finished().slice(-3), ["meadow gathering", "meadow gathered 0", "meadow home"])
	var loser := client.marches.all()[0]
	assert_eq([loser.outcome, loser.losses], [FourXMarch.GATHERED, loser.army])
	assert_eq([client.units_of("guard"), other.client.units_of("guard")], [0, 2])


func test_the_weaker_march_is_beaten_off() -> void:
	await _start({"guard": 12}, {"guard": 4})
	await client.marches.send_to_node("meadow", {"guard": 12})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 4})
	await pass_time(3)
	assert_eq(finished(other.news).slice(-1), ["meadow lost"])
	var beaten := other.client.marches.all()[0]
	assert_eq([beaten.phase, beaten.losses], [FourXMarch.RETURNING, {"guard": 4}])
	assert_eq(client.marches.time_left(client.marches.all()[0]), 55.0, "for all twelve")

	await pass_time(25)
	var holder := client.marches.all()[0]
	assert_eq(client.marches.time_left(holder), 10.0, "for the eight that are left")
	assert_eq([holder.army, holder.losses], [{"guard": 12}, {}])
	assert_eq(client.marches.gathered_by(holder), 30)
	await pass_time(10)
	assert_eq(finished().slice(-1), ["meadow gathered 40"])
	assert_eq(client.marches.all()[0].losses, {"guard": 4})
	await pass_time(3)
	assert_eq(client.units_of("guard"), 8)
	assert_does_not_have(finished(other.news), "meadow gathered 0")


## The two that are left can carry 10 of the 45. So they leave right after the fight, and the rest
## stays in the node. The map shows that nobody is there, and the client asks at once.
func test_who_is_left_drops_what_is_too_much() -> void:
	await _start({"guard": 12}, {"guard": 10})
	await client.marches.send_to_node("meadow", {"guard": 12})
	await pass_time(45)
	await other.client.marches.send_to_node("meadow", {"guard": 10})
	await pass_time(2)
	assert_eq(client.marches.gathered_by(client.marches.all()[0]), 44)
	await pass_time(1.5)
	await _look_at_the_map(client)
	assert_eq(finished().slice(-1), ["meadow gathered 10"])
	assert_eq(client.marches.all()[0].losses, {"guard": 10})
	var attack := await _last_report(client)
	assert_eq(attack.kind, "march.attacked")
	assert_eq([attack.payload["lost"]], [{"food": 35.0}])
	var result: Dictionary = attack.payload["result"]
	assert_eq([result["winner"]], ["defender"])
	await _look_at_the_map(client)
	var meadow := client.map.nodes_in(NODES)[0]
	assert_eq([meadow.left, meadow.occupied_by], [490, ""])


## All of them fall. The one who was there first had the node, but nobody is left to carry anything.
func test_two_equal_marches_beat_each_other() -> void:
	await _start({"guard": 5}, {"guard": 5})
	await client.marches.send_to_node("meadow", {"guard": 5})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 5})
	await pass_time(3)
	assert_eq(finished(other.news).slice(-1), ["meadow draw"])
	await pass_time(20)
	assert_eq(finished().slice(-2), ["meadow gathered 0", "meadow home"])
	assert_eq(client.marches.all()[0].losses, {"guard": 5})
	assert_eq(other.client.marches.all()[0].losses, {"guard": 5})
	await _look_at_the_map(client)
	assert_eq(client.map.nodes_in(NODES)[0].left, 500)


func test_a_draw_leaves_the_node_to_the_first() -> void:
	await _start({"wall": 10}, {"wall": 10})
	await client.marches.send_to_node("meadow", {"wall": 10})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"wall": 10})
	await pass_time(3)
	var late := other.client.marches.all()[0]
	assert_eq([late.outcome, late.losses], [FourXMarch.DRAW, {}])
	await pass_time(15)
	assert_eq(finished().slice(-1), ["meadow gathered 20"])
	assert_eq(client.marches.all()[0].losses, {})
	await pass_time(3)
	assert_eq([client.units_of("wall"), other.client.units_of("wall")], [10, 10])


## The raider's guards hit harder when they attack, and the keeper's stand longer when they defend.
## With the drill the raider would have won, but that is learned after they left.
func test_each_side_has_what_it_had_when_it_left() -> void:
	await _start({"guard": 10}, {"guard": 10}, "keeper", "raider")
	assert_eq(client.marches.capacity_of({"guard": 10}), 55)
	await client.marches.send_to_node("meadow", {"guard": 10})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 10})
	await other.client.research("drill")
	await pass_time(3)
	assert_eq(finished(other.news).slice(-2), ["drill 1", "meadow lost"])
	await pass_time(26)
	assert_eq(finished().slice(-2), ["meadow gathered 5", "meadow home"])
	assert_eq(client.marches.all()[0].losses, {"guard": 9})


## One after the other: the first one makes it easy for the second.
func test_the_holder_fights_everybody_who_comes() -> void:
	await _start({"guard": 9, "carrier": 4}, {"guard": 13})
	await client.marches.send_to_node("meadow", {"guard": 9, "carrier": 4})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 6})
	await pass_time(1)
	await other.client.marches.send_to_node("meadow", {"guard": 7})
	await pass_time(3)
	assert_eq(finished(other.news).slice(-2), ["meadow lost", "meadow gathering"])
	await pass_time(26)
	assert_eq(finished().slice(-2), ["meadow gathered 0", "meadow home"])
	assert_eq(client.marches.all()[0].losses, {"guard": 9, "carrier": 4})
	var kinds := (await _reports_of(client)).map(
		func(report: FourXReport) -> String: return report.kind
	)
	assert_eq(kinds, ["march.gathered", "march.attacked", "march.attacked"])


func test_an_ally_finds_the_node_taken() -> void:
	await _start({"guard": 3}, {"guard": 9})
	await client.alliance.found("The Hall", "HALL")
	await pass_time(1)
	await let_into_alliance(other, client)
	await client.marches.send_to_node("meadow", {"guard": 3})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 9})
	await pass_time(3)
	assert_eq(finished(other.news).slice(-1), ["meadow occupied"])
	await pass_time(10)
	assert_eq(finished().slice(-1), ["meadow gathered 15"])


## What counts is the moment of the arrival.
func test_joining_on_the_way_keeps_the_peace() -> void:
	await _start({"guard": 3}, {"guard": 9})
	await client.alliance.found("The Hall", "HALL")
	await client.marches.send_to_node("meadow", {"guard": 3})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 9})
	await pass_time(1)
	await let_into_alliance(other, client)
	await pass_time(2)
	assert_eq(finished(other.news).slice(-1), ["meadow occupied"])


## The holder looks only after they are in one alliance, and the fight was before that.
func test_leaving_on_the_way_and_coming_back_after_the_fight() -> void:
	await _start({"guard": 3}, {"guard": 9})
	await client.alliance.found("The Hall", "HALL")
	await pass_time(1)
	await let_into_alliance(other, client)
	await client.marches.send_to_node("meadow", {"guard": 3})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 9})
	await pass_time(1)
	assert_true((await other.client.alliance.leave()).ok)
	line.is_cut = true
	other.line.is_cut = true
	await pass_time(4)
	line.is_cut = false
	other.line.is_cut = false
	await let_into_alliance(other, client)
	await pass_time(10)
	assert_eq(finished().slice(-2), ["meadow gathered 0", "meadow home"])
	assert_has(finished(other.news), "meadow gathering")


func test_is_called_back_after_it_beat_somebody() -> void:
	await _start({"guard": 12}, {"guard": 4})
	await client.marches.send_to_node("meadow", {"guard": 12})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 4})
	await pass_time(10)
	assert_true((await client.marches.recall(client.marches.all()[0])).ok)
	assert_eq(finished().slice(-1), ["meadow gathered 12"])
	assert_eq(client.marches.all()[0].losses, {"guard": 4})
	await pass_time(3)
	assert_eq([client.units_of("guard"), client.amount_of("food")], [8, 1000])


## The client doesn't know yet that it was driven off, and learns it from the refusal.
func test_can_not_be_called_back_after_it_was_driven_off() -> void:
	await _start({"guard": 8}, {"guard": 10})
	await client.marches.send_to_node("meadow", {"guard": 8})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 10})
	await pass_time(4)
	assert_eq(client.marches.all()[0].phase, FourXMarch.GATHERING)
	var result := await client.marches.recall(client.marches.all()[0])
	assert_eq(result.reason, "MARCH_NOT_RECALLABLE")
	await until_answered()
	assert_eq(finished().slice(-1), ["meadow gathered 0"])


## Nobody but the holder asks the server anything until all of it is over.
func test_the_holder_looks_first() -> void:
	await _start({"guard": 12}, {"guard": 4})
	await client.marches.send_to_node("meadow", {"guard": 12})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 4})
	other.line.is_cut = true
	await pass_time(50)
	assert_eq(finished().slice(-2), ["meadow gathered 40", "meadow home"])
	assert_does_not_have(finished(other.news), "meadow lost")
	other.line.is_cut = false
	other.client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await pass_time(1)
	assert_eq(finished(other.news).slice(-2), ["meadow lost", "meadow home"])


## The same the other way round, with a march that slept through all of it.
func test_the_attacker_looks_first() -> void:
	await _start({"guard": 8}, {"guard": 10})
	await client.marches.send_to_node("meadow", {"guard": 8})
	await pass_time(4)
	line.is_cut = true
	await other.client.marches.send_to_node("meadow", {"guard": 10})
	await pass_time(40)
	assert_eq(finished(other.news).slice(-2), ["meadow gathered 10", "meadow home"])
	assert_eq(finished().slice(-1), ["meadow gathering"])
	line.is_cut = false
	clock.sleep(600)
	skip(600)
	await pass_time(40)
	assert_eq(finished().slice(-3), ["meadow gathering", "meadow gathered 0", "meadow home"])
	assert_eq(finished().count("meadow gathered 0"), 1)


func test_a_node_runs_dry_for_who_is_left() -> void:
	await _start({"guard": 10}, {"guard": 5})
	await client.marches.send_to_node("pond", {"guard": 10})
	await pass_time(4)
	await other.client.marches.send_to_node("pond", {"guard": 3})
	await pass_time(8)
	assert_eq(finished().slice(-1), ["pond gathered 20"])
	assert_eq(client.marches.all()[0].losses, {"guard": 3})
	await other.client.marches.send_to_node("pond", {"guard": 2})
	await pass_time(2)
	assert_eq(finished(other.news).slice(-1), ["pond no-target"])


## Half of the fallen are only wounded, once each march is home.
func test_the_fallen_of_both_sides_can_be_wounded() -> void:
	await _start({"guard": 8}, {"guard": 10})
	await client.upgrade("hospital")
	await other.client.upgrade("hospital")
	await pass_time(1)
	await client.marches.send_to_node("meadow", {"guard": 8})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 10})
	await pass_time(5)
	assert_eq(other.client.wounded_of("guard"), 0)
	await pass_time(25)
	assert_eq([client.wounded_of("guard"), other.client.wounded_of("guard")], [4, 4])
	assert_eq([(await _last_report(client)).payload["wounded"]], [{"guard": 4.0}])


## The report has the attacker as they were in the fight, and not when the holder looks.
func test_a_report_says_who_it_was() -> void:
	await _start({"guard": 12}, {"guard": 4})
	await other.client.alliance.found("The Horde", "HRD")
	await client.marches.send_to_node("meadow", {"guard": 12})
	await pass_time(5)
	await other.client.marches.send_to_node("meadow", {"guard": 4})
	line.is_cut = true
	other.line.is_cut = true
	await pass_time(4)
	other.line.is_cut = false
	assert_true((await other.client.profile.set_avatar("second")).ok)
	assert_true((await other.client.alliance.leave()).ok)
	line.is_cut = false
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await pass_time(2)

	var attack := await _last_report(client)
	assert_eq(attack.kind, "march.attacked")
	assert_eq(attack.id, other.client.marches.all()[0].id)
	assert_eq(attack.players.map(_describe), [[_id_of(other), "first", "HRD"]])
	assert_eq([attack.payload["attackerBaseId"]], [_id_of(other)])
	await pass_time(5)
	var beaten := await _last_report(other.client)
	assert_eq([beaten.kind, beaten.payload["nodeId"]], ["march.fought", "meadow"])


## The answer to the order gets lost, and the march fights all the same.
func test_a_lost_answer_changes_nothing() -> void:
	await _start({"guard": 12}, {"guard": 4})
	await client.marches.send_to_node("meadow", {"guard": 12})
	await pass_time(5)
	other.line.lost_answers = 2
	var army: Dictionary[String, int] = {"guard": 4}
	start(other.client.marches.send_to_node.bind("meadow", army))
	await pass_time(8)
	assert_true(results[0].ok)
	assert_eq(finished(other.news).slice(-2), ["meadow lost", "meadow home"])


## Both players' units, and the roles that make them stronger.
func _start(
	army: Dictionary[String, int],
	other_army: Dictionary[String, int],
	role_id: String = "",
	other_role_id: String = ""
) -> void:
	other = join()
	await _prepare(client, army, role_id)
	await _prepare(other.client, other_army, other_role_id)


func _prepare(player: FourXClient, army: Dictionary[String, int], role_id: String) -> void:
	await player.sign_in()
	if role_id:
		assert_true((await player.choose_role(role_id)).ok)
	for unit_id: String in army:
		assert_true((await player.train(unit_id, army[unit_id])).ok)
		await pass_time(army[unit_id])


func _look_at_the_map(player: FourXClient) -> void:
	player.map.is_known(NODES)
	await pass_time(0.5)


func _reports_of(player: FourXClient) -> Array[FourXReport]:
	player.reports.all()
	await pass_time(0.5)
	return player.reports.all()


func _last_report(player: FourXClient) -> FourXReport:
	return (await _reports_of(player))[0]


func _describe(player: FourXReportPlayer) -> Array[String]:
	return [player.base_id, player.avatar, player.alliance_tag]


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
