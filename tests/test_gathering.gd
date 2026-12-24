extends "support/client_test.gd"
## Marches to the nodes on the map as a game sees them: asking, sending, calling back and listening.
##
## The way to the quarry takes 4 seconds and to the meadow 2, and both give one a second. A guard
## carries 5.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const QUARRY := Rect2i(4, 4, 1, 1)
const ALL := Rect2i(0, 0, 5, 5)


func before_each() -> void:
	super()
	server.set_units("guard", 20)


func test_knows_nothing_before_signing_in() -> void:
	assert_eq(client.marches.capacity_of({"guard": 1}), 5, "the content pack says so")
	assert_eq(client.marches.gathered_by(FourXMarch.new()), 0)
	assert_eq(reasons(client.marches.missing_for_node("meadow", {"guard": 1})), ["NOT_SIGNED_IN"])
	assert_eq((await client.marches.send_to_node("meadow", {"guard": 1})).reason, "NOT_SIGNED_IN")
	assert_eq(line.sent.size(), 0)


func test_shows_a_march_there_and_back() -> void:
	await _start_a_march("quarry", 2)
	var home := Rect2(client.map.home()).get_center()
	var target := Vector2(4.5, 4.5)
	var march := client.marches.all()[0]
	assert_eq(client.marches.position_of(march), home)
	clock.advance(2)
	assert_almost_eq(client.marches.position_of(march), (home + target) / 2.0, Vector2.ONE * 0.01)
	clock.advance(2)
	for time: int in 2:
		assert_eq(client.marches.position_of(march), target)
		assert_eq(client.marches.time_left(march), 10.0 - 5.0 * time)
		clock.advance(5)
	assert_eq(client.marches.time_left(march), 4.0)
	clock.advance(2)
	assert_almost_eq(client.marches.position_of(march), (home + target) / 2.0, Vector2.ONE * 0.01)
	clock.advance(2)
	assert_eq(client.marches.position_of(march), home)
	assert_eq(client.marches.gathered_by(march), 10, "it is still known")


## Only the server knows whether it could gather. Nothing is told or shown before that.
func test_waits_at_the_node_for_a_connection() -> void:
	await _start_a_march("quarry", 2)
	clock.advance(1)
	line.is_cut = true
	clock.advance(30)
	var march := client.marches.all()[0]
	assert_eq([march.phase, march.outcome], [FourXMarch.OUTBOUND, ""])
	assert_eq(client.marches.position_of(march), Vector2(4.5, 4.5))
	assert_eq([client.marches.time_left(march), client.marches.gathered_by(march)], [0.0, 0])
	assert_eq(finished(), [])

	line.is_cut = false
	clock.advance(15)
	assert_eq(finished(), ["quarry gathering", "quarry gathered 10", "quarry home"])


## When it leaves at the latest is known, so it walks home by the clock.
func test_leaves_its_node_without_a_connection() -> void:
	await _start_a_march("quarry", 2)
	clock.advance(5)
	line.is_cut = true
	clock.advance(11)
	var march := client.marches.all()[0]
	assert_eq([march.phase, march.outcome], [FourXMarch.RETURNING, ""])
	assert_eq([client.marches.time_left(march), client.marches.gathered_by(march)], [2.0, 10])
	clock.advance(20)
	assert_eq(client.marches.all()[0].phase, FourXMarch.RETURNING, "its units aren't back yet")
	assert_eq(finished(), ["quarry gathering"])
	line.is_cut = false
	clock.advance(15)
	assert_eq(finished(), ["quarry gathering", "quarry gathered 10", "quarry home"])


## A game may use the same dictionary for the next army.
func test_an_order_stays_as_it_was_given() -> void:
	await client.sign_in()
	line.lost_answers = 1
	var army: Dictionary[String, int] = {"guard": 4}
	@warning_ignore("missing_await")
	client.marches.send_to_node("quarry", army)
	army["guard"] = 9
	clock.advance(2)
	var bodies := line.sent_to("/marches").map(
		func(request: RequestScript) -> Variant: return request.body
	)
	var expected := {"nodeId": "quarry", "army": {"guard": 4}}
	assert_eq(bodies, [expected, expected])


## It has no hostile army to tell of.
func test_the_report_of_a_march_to_a_node_is_a_plain_one() -> void:
	await client.sign_in()
	var friend := server.add_player("Friend")
	server.set_alliance(friend, server.add_alliance(_own_id(), "The Hall", "HALL"))
	server.set_node("quarry", 10, friend)
	for node_id: String in ["quarry", "meadow"]:
		await _start_a_march(node_id, 1)
		clock.advance(1)
		if node_id == "meadow":
			await client.marches.recall(client.marches.all()[1])
		clock.advance(8)
	client.reports.all()
	clock.advance(1)
	var kinds: Array[String] = []
	for report: FourXReport in client.reports.all():
		assert_false(report is FourXMarchReport)
		kinds.append(report.kind)
	assert_eq(kinds, ["march.recalled", "march.occupied", "alliance.memberJoined"])
	for report: FourXReport in client.reports.all().slice(0, 2):
		assert_eq([report.payload["spawnId"]], [null])


## A game shows what the base gained in the handler of the signal.
func test_the_base_is_right_when_a_march_is_told() -> void:
	await _start_a_march("quarry", 2)
	var seen: Array = []
	client.marches.gathered.connect(
		func(march: FourXMarch) -> void:
			var gains := [march.reward.resources, client.amount_of("planks")]
			seen.append([march.phase, march.outcome] + gains)
	)
	client.marches.returned.connect(
		func(march: FourXMarch) -> void:
			var gains := [march.reward.resources, client.amount_of("planks")]
			seen.append([march.phase, client.units_of("guard")] + gains)
	)
	clock.advance(18)
	var expected := [
		[FourXMarch.RETURNING, FourXMarch.GATHERED, {"planks": 10}, 0],
		[FourXMarch.HOME, 20, {"planks": 10}, 10],
	]
	assert_eq(seen, expected)


## A server that is a little behind says that the march isn't there yet.
func test_asks_again_when_the_server_is_behind() -> void:
	await _start_a_march("quarry", 2)
	line.seconds_back = 0.05
	server.skip(-0.5)
	clock.advance(4.2)
	assert_eq(finished(), [])
	clock.advance(0.5)
	assert_eq(finished(), ["quarry gathering"])
	clock.advance(20)
	assert_eq(finished(), ["quarry gathering", "quarry gathered 10", "quarry home"])


## A finished base asks for nothing while a march walks. While it gathers there is one look every
## half minute, because somebody can come for the node.
func test_reads_the_base_only_when_something_can_happen() -> void:
	server.fill_storage()
	await _start_a_march("quarry", 20)
	clock.advance(4)
	line.sent.clear()
	clock.advance(99)
	assert_eq(line.sent.size(), 3)
	clock.advance(75)
	line.sent.clear()
	clock.advance(300)
	assert_eq(line.sent, [] as Array[RequestScript], "it is home")


func test_somebody_else_gets_the_node() -> void:
	await _start_a_march("quarry", 4)
	line.has_doorbell = true
	clock.advance(10)
	server.set_node("quarry", 300, server.add_player("Rival"))
	assert_eq(finished(), ["quarry gathering", "quarry gathered 6"])
	assert_eq(client.marches.time_left(client.marches.all()[0]), 4.0)
	clock.advance(4)
	assert_eq(client.amount_of("planks"), 6)


## The client can't know what the base had when the other phone sent the march. It goes by the time.
func test_a_march_from_before_a_restart_never_has_more_than_it_can_carry() -> void:
	await _start_a_march("quarry", 2)
	await client.choose_role("raider")
	clock.advance(6)
	client.free()
	client = make_client()
	await client.sign_in()
	var march := client.marches.all()[0]
	assert_eq(client.marches.capacity_of(march.army), 11)
	assert_eq(client.marches.gathered_by(march), 2)
	line.is_cut = true
	clock.advance(30)
	assert_eq(client.marches.gathered_by(march), 10, "not the 11 it would carry now")


func test_the_map_shows_who_gathers_and_what_is_left() -> void:
	await _start_a_march("quarry", 2)
	_look_at_everything(1)
	line.sent.clear()
	_look_at_everything(2.9)
	assert_eq(_map_reads(), 0)
	_look_at_everything(0.4)
	assert_eq([_map_reads(), _quarry().occupied_by == _own_id()], [1, true])
	_look_at_everything(9)
	assert_eq([_map_reads(), _quarry().left], [1, 500])
	_look_at_everything(1.2)
	assert_eq([_map_reads(), _quarry().left, _quarry().occupied_by], [2, 490, ""])
	_look_at_everything(4)
	assert_eq(_map_reads(), 2, "coming home changes nothing there")


func test_the_map_is_right_after_a_march_was_called_back() -> void:
	await _start_a_march("quarry", 2)
	clock.advance(7)
	_look_at_everything(0.5)
	await client.marches.recall(client.marches.all()[0])
	_look_at_everything(0.5)
	assert_eq([_quarry().left, _quarry().occupied_by], [497, ""])


## Whoever signs in next has other marches.
func test_forgets_everything_after_signing_out() -> void:
	await _start_a_march("quarry", 2)
	clock.advance(6)
	var march := client.marches.all()[0]
	client.sign_out()
	clock.advance(1)
	assert_eq([client.marches.gathered_by(march), client.marches.time_left(march)], [0, 0.0])
	assert_eq([client.marches.get("_gatherings")], [{}])


func _start_a_march(node_id: String, guards: int) -> void:
	await client.sign_in()
	assert_true((await client.marches.send_to_node(node_id, {"guard": guards})).ok)


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _quarry() -> FourXMapNode:
	return client.map.nodes_in(QUARRY)[0]


## Asks ten times a second, like a screen that shows the map.
func _look_at_everything(seconds: float) -> void:
	for time: int in roundi(seconds * 10.0):
		client.map.is_known(ALL)
		clock.advance(0.1)
	client.map.is_known(ALL)


## Of the piece with the quarry.
func _map_reads() -> int:
	return (
		line
		. sent
		. filter(func(request: RequestScript) -> bool: return "x=3&y=3&" in request.path)
		. size()
	)
