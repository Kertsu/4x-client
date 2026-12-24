extends "support/client_test.gd"
## Another player comes for the node of a march, and the client finds out. Nobody tells it.
##
## The way to the quarry takes 4 seconds, and it gives one a second. A guard carries 5 and falls to
## another guard.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const ALL := Rect2i(0, 0, 5, 5)

var rival: String


func before_each() -> void:
	super()
	server.set_units("guard", 20)
	rival = server.add_player("Rival")


func test_a_march_that_is_driven_off_is_told_within_half_a_minute() -> void:
	await _start_to_gather(20)
	clock.advance(10)
	server.add_march(rival, "quarry", {"guard": 100})
	clock.advance(19)
	assert_eq(finished(), ["quarry gathering"])
	assert_eq(client.marches.gathered_by(client.marches.all()[0]), 29, "nobody has told it")
	var told: Array[FourXMarch] = []
	client.marches.gathered.connect(func(march: FourXMarch) -> void: told.append(march))
	clock.advance(1)
	assert_eq(finished(), ["quarry gathering", "quarry gathered 0", "quarry home"])
	assert_eq([told[0].reward.resources, told[0].losses], [{}, told[0].army])
	assert_eq(client.marches.gathered_by(told[0]), 0)
	assert_eq(client.units_of("guard"), 0)
	clock.advance(100)
	assert_eq(finished().size(), 3)


func test_a_march_that_is_driven_off_in_a_sleep_is_told_once() -> void:
	await _start_to_gather(20)
	server.add_march(rival, "quarry", {"guard": 100}, 60)
	line.sent.clear()
	let_phone_sleep(300)
	clock.advance(5)
	assert_eq(finished(), ["quarry gathering", "quarry gathered 0", "quarry home"])
	assert_eq(_base_reads(), 1)


func test_a_lost_connection_leaves_one_read_and_not_many() -> void:
	await _start_to_gather(20)
	server.add_march(rival, "quarry", {"guard": 100}, 10)
	server.is_reachable = false
	clock.advance(80)
	assert_eq(finished(), ["quarry gathering"])
	server.is_reachable = true
	line.sent.clear()
	clock.advance(29)
	assert_eq(finished(), ["quarry gathering", "quarry gathered 0", "quarry home"])
	assert_eq(_base_reads(), 1)


func test_asks_at_once_when_the_map_shows_somebody_else() -> void:
	await _start_to_gather(20)
	_look_at_the_map(1)
	server.add_march(rival, "quarry", {"guard": 100})
	line.sent.clear()
	_look_at_the_map(10.5)
	assert_has(finished(), "quarry gathered 0")
	assert_eq(_base_reads(), 1)
	assert_eq(client.map.nodes_in(ALL)[1].occupied_by, rival)


func test_asks_at_once_when_the_map_shows_nobody() -> void:
	await _start_to_gather(20)
	_look_at_the_map(1)
	server.add_march(rival, "quarry", {"guard": 20})
	_look_at_the_map(10.5)
	assert_has(finished(), "quarry gathered 0")


## The map is read every ten seconds, and what it shows is right.
func test_does_not_ask_when_the_map_shows_the_own_march() -> void:
	await _start_to_gather(20)
	_look_at_the_map(1)
	line.sent.clear()
	_look_at_the_map(28)
	assert_eq(_base_reads(), 0)


## The map says that nobody is there, after the time of the march is up and before the base is read
## for that. The map is no news then.
func test_does_not_ask_twice_when_a_march_just_left() -> void:
	await _start_to_gather(2)
	line.seconds_back = 1
	clock.advance(9.5)
	line.sent.clear()
	# Its answer is on the way until then, so the map leaves only when the time is up.
	client.reports.all()
	clock.advance(0.1)
	client.map.is_known(Rect2i(4, 4, 1, 1))
	clock.advance(4)
	assert_string_ends_with(line.sent[0].path, "/reports")
	assert_string_starts_with(line.sent[1].path, "/map?")
	assert_string_contains(line.sent[1].path, "x=3&y=3&")
	assert_has(finished(), "quarry gathered 10")
	assert_eq(_base_reads(), 1)


## The first 12 of the 20 seconds that seven guards need, before three of them fall.
func test_who_beats_somebody_off_goes_on_with_less() -> void:
	await _start_to_gather(7)
	clock.advance(12)
	server.add_march(rival, "quarry", {"guard": 3})
	clock.advance(7.5)
	var march := client.marches.all()[0]
	assert_eq([client.marches.gathered_by(march), client.marches.time_left(march)], [19, 15.5])
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq([client.marches.gathered_by(march), client.marches.time_left(march)], [19, 0.5])
	assert_eq([client.marches.all()[0].army, client.marches.all()[0].losses], [{"guard": 7}, {}])
	clock.advance(0.5)
	assert_eq(finished().slice(-1), ["quarry gathered 20"])
	assert_eq(client.marches.all()[0].losses, {"guard": 3})
	clock.advance(4)
	assert_eq([client.units_of("guard"), client.amount_of("planks")], [17, 20])


func test_fights_for_a_node_on_arrival() -> void:
	await client.sign_in()
	server.add_march(rival, "quarry", {"guard": 6})
	for guards: int in [2, 6]:
		assert_true((await client.marches.send_to_node("quarry", {"guard": guards})).ok)
		clock.advance(4)
	assert_eq(finished(), ["quarry lost", "quarry home", "quarry gathering"])
	var lost := client.marches.all()[0]
	assert_eq([lost.outcome, lost.losses], [FourXMarch.LOST, {"guard": 2}])
	var won := client.marches.all()[1]
	assert_eq([won.phase, won.losses], [FourXMarch.GATHERING, {}])
	assert_eq(client.marches.time_left(won), 10.0)
	clock.advance(10)
	assert_eq(client.marches.all()[1].losses, {"guard": 4})


## Sends them to the quarry and waits until they are there.
func _start_to_gather(guards: int) -> void:
	await client.sign_in()
	assert_true((await client.marches.send_to_node("quarry", {"guard": guards})).ok)
	clock.advance(4)
	assert_eq(finished(), ["quarry gathering"])


## Asks ten times a second, like a screen that shows the map.
func _look_at_the_map(seconds: float) -> void:
	for time: int in roundi(seconds * 10.0):
		client.map.is_known(ALL)
		clock.advance(0.1)


func _base_reads() -> int:
	return (
		line
		. sent_to("/bases/" + sessions.find_session("line").base_id)
		. filter(func(request: RequestScript) -> bool: return request.method == RequestScript.GET)
		. size()
	)
