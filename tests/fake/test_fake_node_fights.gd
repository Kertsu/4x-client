extends "../support/client_test.gd"
## What `add_march` and `set_node` of the fake server do, and what has happened at a node before
## somebody changes sides or looks.
##
## The way to the quarry takes 4 seconds, and it gives one a second. A guard carries 5.

const QUARRY := Rect2i(4, 4, 1, 1)

var rival: String


func before_each() -> void:
	super()
	server.set_units("guard", 20)
	rival = server.add_player("Rival")


func test_a_march_of_a_neighbour_gathers_and_leaves() -> void:
	server.add_march(rival, "quarry", {"guard": 4}, 5)
	await client.sign_in()
	assert_eq(await _quarry_after(4), [500, ""])
	assert_eq(await _quarry_after(12), [500, rival])
	assert_eq(await _quarry_after(11), [480, ""])


func test_nobody_marches_without_a_base_a_place_or_an_army() -> void:
	server.add_march("nobody", "quarry", {"guard": 1})
	assert_push_error("has no base nobody")
	server.add_march(rival, "quary", {"guard": 1})
	assert_push_error("has no quary")
	for units: Dictionary in [{}, {"guard": 0}, {"dragon": 1}, {"archer": 1}]:
		var army: Dictionary[String, int] = {}
		army.assign(units)
		server.add_march(rival, "quarry", army)
		assert_push_error("can't march")
	await client.sign_in()
	assert_eq(await _quarry_after(1), [500, ""])


func test_an_ally_does_not_fight() -> void:
	await _start_to_gather()
	server.set_alliance(rival, server.add_alliance(_own_id(), "The Hall", "HALL"))
	server.add_march(rival, "quarry", {"guard": 100})
	clock.advance(30)
	assert_eq(finished(), ["quarry gathering", "quarry gathered 25", "quarry home"])


## Whoever changes sides does so after what has happened already, also when nobody has looked.
func test_changing_sides_changes_no_fight_from_before() -> void:
	await _start_to_gather()
	var hall := server.add_alliance(_own_id(), "The Hall", "HALL")
	server.add_march(rival, "quarry", {"guard": 100}, 5)
	clock.advance(6)
	server.set_alliance(rival, hall)
	clock.advance(20)
	assert_eq(finished(), ["quarry gathering", "quarry gathered 0", "quarry home"])


func test_founding_one_leaves_the_old_one_after_what_happened() -> void:
	await _start_to_gather()
	server.set_alliance(rival, server.add_alliance(_own_id(), "The Hall", "HALL"))
	server.add_march(rival, "quarry", {"guard": 100}, 5)
	clock.advance(6)
	server.add_alliance(rival, "The Horde", "HRD")
	clock.advance(24)
	assert_eq(finished().slice(-2), ["quarry gathered 25", "quarry home"])


## The report has the name and the picture of the fight.
func test_a_report_shows_the_attacker_as_they_were() -> void:
	await _start_to_gather()
	server.set_profile(rival, "first", "", "", "OLD")
	server.add_march(rival, "quarry", {"guard": 1}, 2)
	clock.advance(3)
	server.set_profile(rival, "second", "", "", "NEW")
	client.reports.all()
	clock.advance(1)
	var attack := client.reports.all()[0]
	assert_eq(attack.kind, "march.attacked")
	var shown := attack.players[0]
	assert_eq([shown.name, shown.avatar, shown.alliance_tag], ["Rival", "first", "OLD"])
	assert_eq([attack.payload["lost"], attack.payload["nodeId"]], [{}, "quarry"])


func _start_to_gather() -> void:
	await client.sign_in()
	assert_true((await client.marches.send_to_node("quarry", {"guard": 5})).ok)
	clock.advance(4)


## What is left in it, and who is there.
func _quarry_after(seconds: float) -> Array:
	clock.advance(seconds)
	client.map.is_known(QUARRY)
	clock.advance(0.1)
	var quarry := client.map.nodes_in(QUARRY)[0]
	return [quarry.left, quarry.occupied_by]


func _own_id() -> String:
	return sessions.find_session("line").base_id
