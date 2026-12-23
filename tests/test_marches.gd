extends "support/client_test.gd"
## Marches as a game sees them: asking, sending, calling back and listening.

const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const DEN := Rect2i(0, 0, 1, 1)
const ALL := Rect2i(0, 0, 5, 5)

## How often the part said that something is new.
var changes: int


func before_each() -> void:
	super()
	changes = 0
	client.marches.changed.connect(func() -> void: changes += 1)
	server.set_units("guard", 20)


func test_knows_nothing_before_signing_in() -> void:
	assert_false(client.marches.is_known())
	assert_eq(client.marches.all(), [])
	assert_eq([client.marches.limit(), client.marches.size_limit()], [0, 0])
	assert_eq(client.marches.travel_seconds(Vector2i(0, 0)), 0)
	assert_eq(reasons(client.marches.missing_for_spawn("den", {"guard": 1})), ["NOT_SIGNED_IN"])
	assert_eq((await client.marches.send_to_spawn("den", {"guard": 1})).reason, "NOT_SIGNED_IN")
	assert_eq((await client.marches.recall(FourXMarch.new())).reason, "NOT_SIGNED_IN")
	assert_eq(client.marches.time_left(FourXMarch.new()), 0.0)
	assert_eq(line.sent.size(), 0)


## The base has it all, so nothing has to be read first.
func test_is_known_as_soon_as_the_player_is_in() -> void:
	await client.sign_in()
	assert_true(client.marches.is_known())
	assert_eq(changes, 1)
	assert_eq(client.marches.limit(), 2)
	assert_eq(client.marches.size_limit(), 0)
	server.set_research("logistics", 1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(client.marches.size_limit(), 6)


func test_shows_a_march_on_its_way_there_and_back() -> void:
	await _start_a_march("den", 4)
	var home := Rect2(client.map.home()).get_center()
	var target := Vector2(0.5, 0.5)
	var march := client.marches.all()[0]
	assert_eq([march.spawn_id, march.tile, march.level], ["den", Vector2i(0, 0), 1])
	assert_eq([march.encounter_id, march.army], ["wolves", {"guard": 4}])
	assert_eq([march.phase, march.outcome], [FourXMarch.OUTBOUND, ""])
	assert_eq(client.marches.position_of(march), home)

	clock.advance(1.5)
	assert_almost_eq(client.marches.position_of(march), (home + target) / 2.0, Vector2.ONE * 0.01)
	assert_eq(client.marches.time_left(march), 1.5)
	clock.advance(1.5)
	assert_almost_eq(client.marches.position_of(march), target, Vector2.ONE * 0.01)
	assert_eq(client.marches.time_left(march), 3.0, "and now it is about the way home")
	clock.advance(1)
	var way_home := target.lerp(home, 1.0 / 3.0)
	assert_almost_eq(client.marches.position_of(march), way_home, Vector2.ONE * 0.01)
	clock.advance(2)
	assert_eq(client.marches.position_of(march), home)
	assert_eq(client.marches.time_left(march), 0.0)

	assert_eq(march.phase, FourXMarch.OUTBOUND, "it is what it was when it was asked for")
	assert_eq(client.marches.all()[0].phase, FourXMarch.HOME)


## It walks home from where it turned around, and not from its target.
func test_shows_where_a_march_is_that_was_called_back() -> void:
	await _start_a_march("den", 4)
	var home := Rect2(client.map.home()).get_center()
	var march := client.marches.all()[0]
	clock.advance(2)
	var turned := client.marches.position_of(march)
	await client.marches.recall(march)
	assert_almost_eq(client.marches.position_of(march), turned, Vector2.ONE * 0.01)
	assert_eq(client.marches.time_left(march), 2.0)

	clock.advance(1)
	var halfway := (turned + home) / 2.0
	assert_almost_eq(client.marches.position_of(march), halfway, Vector2.ONE * 0.01)
	clock.advance(1)
	assert_eq(client.marches.position_of(march), home)
	assert_eq(finished(), ["den home"])


## The walk goes on by the clock, but how the fight went has to come from the server.
func test_tells_both_moves_in_order_once_there_is_a_connection() -> void:
	await _start_a_march("den", 4)
	line.is_cut = true
	clock.advance(4)
	var march := client.marches.all()[0]
	assert_eq([march.phase, march.outcome], [FourXMarch.RETURNING, ""])
	clock.advance(30)
	assert_eq(client.marches.all()[0].phase, FourXMarch.RETURNING, "its units aren't back yet")
	assert_eq(client.units_of("guard"), 16)
	assert_eq(finished(), [])

	line.is_cut = false
	clock.advance(15)
	assert_eq(finished(), ["den won", "den home"])
	assert_eq(client.units_of("guard"), 19)


func test_tells_two_marches_in_the_order_it_happened() -> void:
	await _start_a_march("den", 4)
	clock.advance(0.5)
	await client.marches.send_to_spawn("cave", {"guard": 1})
	let_phone_sleep(600)
	clock.advance(5)
	assert_eq(finished(), ["den won", "cave lost", "den home", "cave home"])


## A game shows what the base gained in the handler of the signal.
func test_the_base_is_right_when_a_march_is_told() -> void:
	await _start_a_march("den", 4)
	var food := client.amount_of("food")
	var seen: Array = []
	client.marches.arrived.connect(
		func(march: FourXMarch) -> void:
			seen.append([march.phase, march.reward.items, client.units_of("guard")])
	)
	client.marches.returned.connect(
		func(march: FourXMarch) -> void:
			var gained := client.amount_of("food") - food
			seen.append([march.phase, march.losses, client.units_of("guard"), gained])
			seen.append([march.reward.resources, march.reward.items])
			seen.append([client.items_of("permit"), client.amount_of("planks")])
	)
	clock.advance(6)

	var expected := [
		[FourXMarch.RETURNING, {"permit": 1}, 16],
		[FourXMarch.HOME, {"guard": 1}, 19, 36],
		[{"food": 30, "planks": 2}, {"permit": 1}],
		[1, 2],
	]
	assert_eq(seen, expected)


func test_tells_nothing_after_the_player_signed_out() -> void:
	await _start_a_march("den", 4)
	client.marches.arrived.connect(func(_march: FourXMarch) -> void: client.sign_out())
	let_phone_sleep(600)
	clock.advance(5)
	assert_eq(finished(), ["den won"])
	assert_eq(client.marches.all(), [])


## The order ran, but nobody could say so for half a minute.
func test_an_army_that_left_without_an_answer_is_told_later() -> void:
	await client.sign_in()
	line.lost_answers = 1000
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_send_later("den", {"guard": 4}, results)
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)

	line.lost_answers = 0
	clock.advance(20)
	assert_eq(finished(), ["den won", "den home"])
	assert_eq(client.units_of("guard"), 19)
	assert_eq(client.marches.all().size(), 1)


## The answer to the order is in, and reads that waited for the connection go on right after it.
func test_tells_a_march_only_when_it_moves_that_left_before_waiting_reads() -> void:
	await client.sign_in()
	client.quests.is_known()
	clock.advance(1)
	line.is_cut = true
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.quests.is_known()
	clock.advance(1.2)
	line.is_cut = false
	assert_true((await client.marches.send_to_spawn("den", {"guard": 4})).ok)
	assert_eq(finished(), [])
	assert_eq(client.marches.all().size(), 1)
	assert_eq(client.marches.time_left(client.marches.all()[0]), 3.0)

	clock.advance(3)
	assert_eq(finished(), ["den won"])
	clock.advance(3)
	assert_eq(finished(), ["den won", "den home"])


## The answer to an order can be the first to say what a march did. The reads that wait for it tell
## nothing before that, and nothing again.
func test_tells_a_march_once_that_the_answer_to_an_order_knows_of() -> void:
	await _start_a_march("den", 4)
	client.quests.is_known()
	clock.advance(1)
	line.is_cut = true
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.quests.is_known()
	clock.advance(2.5)
	line.is_cut = false
	assert_true((await client.upgrade("storehouse")).ok)
	assert_eq(finished(), ["den won"])
	clock.advance(10)
	assert_eq(finished(), ["den won", "den home", "storehouse 1"])


## A game may use the same dictionary for the next army.
func test_an_order_stays_as_it_was_given() -> void:
	await client.sign_in()
	line.lost_answers = 1
	var army: Dictionary[String, int] = {"guard": 4}
	@warning_ignore("missing_await")
	_send_later("den", army, [])
	army["guard"] = 9
	clock.advance(2)
	var bodies := line.sent_to("/marches").map(
		func(request: RequestScript) -> Variant: return request.body
	)
	var expected := {"spawnId": "den", "army": {"guard": 4}}
	assert_eq(bodies, [expected, expected])
	assert_eq(client.units_of("guard"), 16)


## The client knows when a perk ends, also without a connection.
func test_a_perk_lets_more_marches_leave_until_it_ends() -> void:
	var details := {"type": "perk", "seconds": 9, "grants": {"marches": 2, "marchSize": 50}}
	var kinds := {"resources": [], "buildings": [], "items": [{"id": "horn", "effect": details}]}
	server = FourXFakeServer.new(PackInMemory.new(kinds), clock)
	server.add_perk("horn", 5)
	line.switch_to(server)
	client.free()
	client = FourXClient.new(line, PackInMemory.new(kinds), sessions, clock)
	add_child_autofree(client)
	await client.sign_in()
	assert_eq([client.marches.limit(), client.marches.size_limit()], [3, 50])
	line.is_cut = true
	clock.advance(5)
	assert_eq([client.marches.limit(), client.marches.size_limit()], [1, 0])


## A map on a phone knows many pieces, and all the others are still true.
func test_an_arrival_makes_only_its_own_piece_of_the_map_old() -> void:
	await _start_a_march("den", 4)
	_look_at_everything(1)
	assert_true(client.map.spawns_in(DEN)[0].is_there)
	line.sent.clear()
	_look_at_everything(1.9)
	assert_eq(_map_reads(), [])
	_look_at_everything(1.1)
	assert_eq(_map_reads().size(), 1)
	assert_string_contains(_map_reads()[0], "x=0&y=0&")
	assert_false(client.map.spawns_in(DEN)[0].is_there)
	_look_at_everything(3)
	assert_eq(_map_reads().size(), 1, "coming home changes nothing there")


## Another server can be a little behind and still show the army, before it is told as beaten.
func test_the_map_is_read_again_once_the_server_says_that_a_march_arrived() -> void:
	await _start_a_march("den", 4)
	_look_at_everything(1)
	line.seconds_back = 0.05
	server.skip(-0.5)
	_look_at_everything(4)
	assert_eq(finished(), ["den won"])
	assert_false(client.map.spawns_in(DEN)[0].is_there)


func test_a_march_that_turned_around_leaves_the_map_as_it_is() -> void:
	await _start_a_march("den", 4)
	_look_at_everything(1)
	line.sent.clear()
	await client.marches.recall(client.marches.all()[0])
	_look_at_everything(5)
	assert_eq(_map_reads(), [])


## The map isn't asked for while the march arrives.
func test_the_map_is_old_also_when_the_player_looks_later() -> void:
	await _start_a_march("den", 4)
	_look_at_everything(1)
	clock.advance(4)
	line.sent.clear()
	_look_at_everything(1)
	assert_eq(_map_reads().size(), 1)


## The order ran without an answer, so the client hears of the march only when it is over.
func test_the_map_is_old_when_the_client_hears_late_of_a_march() -> void:
	await client.sign_in()
	_look_at_everything(1)
	line.lost_answers = 1000
	@warning_ignore("missing_await")
	_send_later("den", {"guard": 4}, [])
	_look_at_everything(4)
	assert_eq(client.marches.all(), [])
	line.lost_answers = 0
	line.sent.clear()
	_look_at_everything(4)
	assert_eq(client.marches.all().size(), 1)
	assert_eq(_map_reads().size(), 1)
	assert_false(client.map.spawns_in(DEN)[0].is_there)


func test_what_the_map_says_about_an_army_is_what_the_server_says() -> void:
	await client.sign_in()
	_look_at_everything(1)
	for spawn: FourXMapSpawn in client.map.spawns_in(ALL):
		var missing := client.marches.missing_for_spawn(spawn.id, {"guard": 1})
		assert_eq("RALLY_REQUIRED" in reasons(missing), spawn.is_rally_only, spawn.id)


## The calls of the fake server and the marches are about the same armies.
func test_finds_nobody_where_the_fake_server_beat_the_army() -> void:
	server.beat_spawn("den", 5)
	await _start_a_march("den", 4)
	clock.advance(3)
	assert_eq(finished(), ["den no-target"])
	await client.marches.send_to_spawn("den", {"guard": 4})
	clock.advance(3)
	assert_eq(finished().slice(-1), ["den won"])


## An arrival and a return are moments at which the server counts something.
func test_quests_are_old_when_a_march_arrives_and_when_it_is_home() -> void:
	await _start_a_march("den", 4)
	client.quests.all()
	clock.advance(1)
	for reads: int in [1, 1]:
		line.sent.clear()
		client.quests.all()
		clock.advance(0.5)
		assert_eq(line.sent_to("/quests").size(), 0)
		clock.advance(2)
		client.quests.all()
		clock.advance(0.5)
		assert_eq(line.sent_to("/quests").size(), reads)


func _start_a_march(spawn_id: String, guards: int) -> void:
	await client.sign_in()
	assert_true((await client.marches.send_to_spawn(spawn_id, {"guard": guards})).ok)


func _send_later(
	spawn_id: String, army: Dictionary[String, int], results: Array[FourXResult]
) -> void:
	results.append(await client.marches.send_to_spawn(spawn_id, army))


## Asks ten times a second, like a screen that shows the map.
func _look_at_everything(seconds: float) -> void:
	for time: int in roundi(seconds * 10.0):
		client.map.is_known(ALL)
		clock.advance(0.1)
	client.map.is_known(ALL)


func _map_reads() -> Array[String]:
	var paths: Array[String] = []
	for request: RequestScript in line.sent:
		if request.path.begins_with("/map?"):
			paths.append(request.path)
	return paths
