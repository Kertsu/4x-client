extends "support/client_test.gd"
## The map as a game sees it: asking for areas, moving the camera, and listening.

const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const ALL := Rect2i(0, 0, 5, 5)
const SIDE := 40
const BIG := {"width": 1000, "height": 1000, "secondsPerTile": 1}
## What a phone held upright shows, in tiles.
const SCREEN := Vector2i(12, 20)

const PACK := {
	"resources": [{"id": "food", "starting": 100, "defaultStorage": 100}],
	"buildings": [{"id": "hall", "levels": [{"buildSeconds": 1}]}],
}

var changes: int


## Can't show the first piece of the map.
class HalfBlindServer:
	extends FourXFakeServer
	## 400 for a refusal, 500 for a server that fails, and 0 when no answer comes.
	var status := 400

	func send(request: Request) -> Answer:
		if request.path.contains("&x=0&y=0&"):
			return Answer.of(status, '{"error": "INTERNAL"}') if status else Answer.none()
		return await super(request)


func before_each() -> void:
	super()
	changes = 0
	client.map.changed.connect(_count_change)


func test_knows_only_the_size_before_signing_in() -> void:
	assert_eq(client.map.size(), Vector2i(5, 5))
	assert_eq(client.map.home(), Rect2i())
	assert_false(client.map.is_known())
	assert_false(client.map.is_known(ALL))
	assert_false(client.map.is_known(Rect2i(-9, -9, 2, 2)))
	assert_eq(client.map.bases_in(ALL).size(), 0)
	assert_eq(client.map.spawns_in(ALL).size(), 0)
	assert_eq(client.map.nodes_in(ALL).size(), 0)

	clock.advance(1)
	assert_eq(line.sent.size(), 0)


## A loading screen can wait for every part without knowing what each is about.
func test_can_be_asked_like_any_other_part() -> void:
	await client.sign_in()
	var parts: Array[FourXPart] = [client.daily_reward, client.map]
	for part: FourXPart in parts:
		assert_false(part.is_known())
	clock.advance(0.2)
	for part: FourXPart in parts:
		assert_true(part.is_known())

	assert_true(client.map.is_known(client.map.home()))
	assert_false(client.map.is_known(ALL))


func test_shows_what_the_server_and_the_pack_know() -> void:
	await client.sign_in()
	assert_false(client.map.is_known(ALL))
	_look_at(ALL, 1)

	assert_true(client.map.is_known(ALL))
	var own := client.map.bases_in(ALL)
	assert_eq(own.size(), 1)
	assert_true(own[0].is_own)
	assert_eq(own[0].tiles, client.map.home())
	var den := client.map.spawns_in(Rect2i(0, 0, 1, 1))[0]
	assert_eq([den.id, den.tile, den.encounter_id, den.level], ["den", Vector2i.ZERO, "wolves", 1])
	assert_eq(den.army, {"guard": 1})
	assert_eq(den.reward.resources, {"food": 30, "planks": 2})
	assert_eq(den.reward.items, {"permit": 1})
	assert_true(den.is_there)
	assert_eq(den.seconds_until_back, 0.0)
	var quarry := client.map.nodes_in(Rect2i(4, 4, 1, 1))[0]
	assert_eq([quarry.id, quarry.tile, quarry.level], ["quarry", Vector2i(4, 4), 3])
	assert_eq([quarry.resource_id, quarry.amount, quarry.left], ["planks", 500, 500])
	assert_eq([quarry.occupied_by, quarry.seconds_until_full], ["", 0.0])

	assert_eq(client.map.nodes_in(Rect2i(0, 0, 1, 5)).size(), 0, "only what is in the area")
	assert_eq(client.map.spawns_in(Rect2i(1, 0, 1, 5)).size(), 0)


func test_shows_which_army_only_a_rally_can_fight() -> void:
	await client.sign_in()
	_look_at(ALL, 1)
	for spawn: FourXMapSpawn in client.map.spawns_in(ALL):
		assert_eq(spawn.is_rally_only, spawn.id == "lair", spawn.id)

	server.beat_spawn("lair", 60)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look_at(ALL, 1)
	var lair := client.map.spawns_in(Rect2i(2, 2, 1, 1))[0]
	assert_false(lair.is_there)
	assert_true(lair.is_rally_only, "also while it is gone")


func test_a_question_neither_sends_nor_tells() -> void:
	await client.sign_in()
	line.sent.clear()
	_ask_for_everything(ALL)
	assert_eq(line.sent.size(), 0)
	assert_eq(changes, 0)

	clock.advance(0)
	assert_eq(line.sent.size(), 1)
	assert_eq(changes, 1)


## Three kinds of things in every frame, each for a slightly different area.
func test_all_questions_of_a_frame_are_one_screen() -> void:
	await _play_on(BIG)
	var middle := Vector2i(100, 100)
	for frame: int in 60:
		client.map.nodes_in(Rect2i(middle - Vector2i(8, 8), Vector2i(16, 16)))
		client.map.bases_in(Rect2i(middle - Vector2i(30, 5), Vector2i(60, 10)))
		client.map.spawns_in(Rect2i(middle - Vector2i(5, 30), Vector2i(10, 60)))
		clock.advance(1.0 / 60)

	assert_eq(_columns_and_rows_sent()[0], Vector2i(2, 2))
	assert_eq(
		_sorted(_columns_and_rows_sent()),
		_sorted([Vector2i(2, 2), Vector2i(1, 2), Vector2i(3, 2), Vector2i(2, 1), Vector2i(2, 3)])
	)


## The worst place for a screen is where four pieces meet.
func test_a_phone_causes_few_requests() -> void:
	await _play_on({"width": 20, "height": 20, "secondsPerTile": 1, "maxViewportArea": 1600})
	_look_at(Rect2i(Vector2i(3, 2), SCREEN), 5)
	assert_eq(_columns_and_rows_sent().size(), 1)

	var most := {"no limit": [0, 4], "400 tiles": [400, 4], "100 tiles": [100, 9]}
	for case: String in most:
		var limit: int = most[case][0]
		var most_requests: int = most[case][1]
		await _play_on(BIG.merged({"maxViewportArea": limit} if limit else {}))
		_look_at(Rect2i(Vector2i(515, 515), SCREEN), 5)
		assert_true(client.map.is_known(Rect2i(Vector2i(515, 515), SCREEN)), case)
		assert_between(_columns_and_rows_sent().size(), 2, most_requests, case)


func test_reads_first_what_is_nearest_to_the_middle() -> void:
	await _play_on(BIG)
	_look_at(Rect2i(115, 60, 100, 60), 2)

	assert_eq(
		_columns_and_rows_sent(),
		[
			Vector2i(4, 2),
			Vector2i(3, 2),
			Vector2i(4, 1),
			Vector2i(3, 1),
			Vector2i(5, 2),
			Vector2i(5, 1),
			Vector2i(2, 2),
			Vector2i(2, 1),
		]
	)


## Such as a screen that also asks about home, or about a tile that was tapped.
func test_every_question_has_a_middle_of_its_own() -> void:
	await _play_on(BIG)
	for time: int in 3:
		client.map.is_known(Rect2i(500, 500, 120, 120))
		client.map.is_known(Rect2i(30, 30, 9, 2))
		clock.advance(0.1)

	assert_has(_columns_and_rows_sent().slice(0, 2), Vector2i(0, 0))
	assert_has(_columns_and_rows_sent().slice(0, 2), Vector2i(13, 13))


## A timer is never quite on time.
func test_two_questions_a_second_are_enough_for_a_wide_view() -> void:
	await _play_on(BIG)
	server.answer_delay_seconds = 0.06
	var wide := Rect2i(300, 300, 400, 400)
	for time: int in 40:
		client.map.is_known(wide)
		clock.advance(0.516)

	assert_true(client.map.is_known(wide))


## Else a screen that takes long to read would go blank at its edge.
func test_reads_what_nobody_has_seen_before_what_is_old() -> void:
	await _play_on(BIG)
	_look_at(_piece(3, 3), 1)
	clock.advance(20)
	line.sent.clear()
	_look_at(Rect2i(120, 120, 60, 10), 1)

	assert_eq(_columns_and_rows_sent(), [Vector2i(4, 3), Vector2i(3, 3)] as Array[Vector2i])


func test_reads_again_while_somebody_asks() -> void:
	await client.sign_in()
	_look_at(ALL, 1)
	clock.advance(60)
	assert_eq(_columns_and_rows_sent().size(), 4)

	server.add_player("Newcomer")
	assert_eq(client.map.bases_in(ALL).size(), 1)
	_look_at(ALL, 1)
	assert_eq(client.map.bases_in(ALL).size(), 2)
	_look_at(ALL, 8)
	assert_eq(_columns_and_rows_sent().size(), 8)
	_look_at(ALL, 3)
	assert_eq(_columns_and_rows_sent().size(), 12)


## Nothing the base does changes what is on the map.
func test_orders_and_jobs_that_end_do_not_make_it_old() -> void:
	await client.sign_in()
	_look_at(ALL, 1)
	line.sent.clear()
	await client.upgrade("signpost")
	await client.daily_reward.claim()
	_look_at(ALL, 5)

	assert_eq(finished(), ["signpost 1"])
	assert_eq(_columns_and_rows_sent().size(), 0)


func test_reads_again_at_once_when_the_phone_slept() -> void:
	await client.sign_in()
	_look_at(ALL, 1)
	let_phone_sleep(5)
	_look_at(ALL, 1)

	assert_eq(_columns_and_rows_sent().size(), 8)


func test_hears_of_every_change_of_the_server() -> void:
	line.has_doorbell = true
	await client.sign_in()
	_look_at(ALL, 1)
	changes = 0
	server.add_player("Newcomer")
	_look_at(ALL, 1)

	assert_eq(changes, 4)
	assert_eq(client.map.bases_in(ALL).size(), 2)


## Such as with a button that shows the player's own base.
func test_a_camera_that_jumps_reads_the_new_place_first() -> void:
	await _play_on(BIG)
	server.answer_delay_seconds = 0.3
	_look_at(Rect2i(Vector2i(515, 510), SCREEN), 0.2)
	line.sent.clear()
	_look_at(Rect2i(Vector2i(114, 110), SCREEN), 1.6)

	assert_eq(_columns_and_rows_sent().size(), 4)
	for piece: Vector2i in _columns_and_rows_sent():
		assert_lt(piece.x, 5, "nothing where the camera was before")


func test_a_camera_that_moves_leaves_no_queue_behind() -> void:
	await _play_on(BIG)
	server.answer_delay_seconds = 0.2
	line.sent.clear()
	for step: int in 100:
		_ask_for_everything(Rect2i(Vector2i(step * 9, step * 9), SCREEN))
		clock.advance(0.05)
	var passed := _columns_and_rows_sent().size()
	assert_between(passed, 15, 26, "one after the other, for 5 seconds")

	var last := Rect2i(Vector2i(891, 891), SCREEN)
	_look_at(last, 1.2)
	assert_true(client.map.is_known(last))
	assert_lt(_columns_and_rows_sent().size() - passed, 6)
	line.sent.clear()
	_look_at(last, 3)
	assert_eq(_columns_and_rows_sent().size(), 0, "nothing is read that was only passed by")


## Something changes while a piece is on its way, so that one is read again before the next.
func test_never_has_two_reads_waiting() -> void:
	line.has_doorbell = true
	await _play_on(BIG)
	server.answer_delay_seconds = 0.4
	for time: int in 30:
		_ask_for_everything(Rect2i(0, 0, 200, 200))
		if time % 3 == 0:
			client.map._keeper.outdate()
		clock.advance(0.1)
		assert_lt(client._courier._parcels.size(), 2)


func test_an_order_waits_for_one_read_at_most() -> void:
	await _play_on(BIG)
	server.answer_delay_seconds = 1
	_look_at(Rect2i(0, 0, 300, 300), 2.5)
	line.sent.clear()
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_upgrade(results)
	_look_at(Rect2i(0, 0, 300, 300), 1.6)

	assert_eq(line.sent[0].method, "POST")
	assert_true(results[0].ok)


## The engine lets a player read 20 times a second. After that, orders have to wait too.
func test_reads_slowly_also_when_the_server_is_near() -> void:
	await _play_on(BIG)
	_look_at(Rect2i(Vector2i.ZERO, client.map.size()), 5)

	assert_between(_columns_and_rows_sent().size(), 45, 51)


func test_forgets_what_is_far_away() -> void:
	await _play_on(BIG)
	for step: int in 50:
		_look_at(_piece(step % 25, step / 25), 0.1)
	for step: int in 50:
		_look_at(_piece(24, step / 2), 0.1)
	assert_between(client.map._pieces._kept.size(), 10, 40)
	assert_between(client.map._pieces._asked_ms.size(), 1, 12)
	assert_eq(client.map._pieces._distances.size(), client.map._pieces._asked_ms.size())

	line.is_cut = true
	assert_true(client.map.is_known(_piece(24, 20)), "for a camera that comes back")
	assert_false(client.map.is_known(_piece(0, 0)))
	assert_eq(client.map.bases_in(_piece(0, 0)).size(), 0)


func test_there_is_nothing_outside_of_the_map() -> void:
	await client.sign_in()
	line.sent.clear()
	for area: Rect2i in [
		Rect2i(5, 0, 3, 3), Rect2i(-3, 0, 3, 3), Rect2i(0, 5, 9, 9), Rect2i(0, -40, 5, 40)
	]:
		assert_true(client.map.is_known(area))
		_ask_for_everything(area)
	clock.advance(1)
	assert_eq(line.sent.size(), 0)

	var beyond := Rect2i(-100, -100, 1000, 1000)
	_look_at(beyond, 1)
	assert_true(client.map.is_known(beyond))
	assert_eq(client.map.spawns_in(beyond).size(), 3)
	assert_eq(_columns_and_rows_sent().size(), 4)
	for request: FourXConnection.Request in line.sent:
		assert_false(request.path.contains("=-"), "asks for nothing outside")


## The pieces of this map meet in the middle of the base.
func test_a_base_belongs_to_every_area_it_sticks_into() -> void:
	_open({"width": 7, "height": 4, "secondsPerTile": 1, "maxViewportArea": 9})
	var other := server.add_player("Neighbour", Vector2i(2, 2))
	await client.sign_in()
	_look_at(Rect2i(0, 0, 7, 4), 2)

	for x: int in 7:
		for y: int in 4:
			var names := client.map.bases_in(Rect2i(x, y, 1, 1)).map(
				func(base: FourXMapBase) -> String: return base.id
			)
			var is_on_it := Rect2i(2, 2, 2, 2).has_point(Vector2i(x, y))
			assert_eq(other in names, is_on_it, "%d, %d" % [x, y])
	var everybody := client.map.bases_in(Rect2i(0, 0, 7, 4))
	assert_eq(everybody.size(), 2, "each once")


func test_a_beaten_army_comes_back_by_itself() -> void:
	server.beat_spawn("den", 30)
	await client.sign_in()
	_look_at(ALL, 1)
	var den := client.map.spawns_in(Rect2i(0, 0, 1, 1))[0]
	assert_false(den.is_there)
	assert_almost_eq(den.seconds_until_back, 29.0, 0.01)
	assert_eq(den.army, {"guard": 1})

	line.is_cut = true
	clock.advance(28.9)
	assert_false(client.map.spawns_in(Rect2i(0, 0, 1, 1))[0].is_there)
	clock.advance(0.1)
	den = client.map.spawns_in(Rect2i(0, 0, 1, 1))[0]
	assert_true(den.is_there)
	assert_eq(den.seconds_until_back, 0.0)
	assert_eq([den.id, den.tile, den.level], ["den", Vector2i.ZERO, 1])


func test_an_empty_place_fills_up_by_itself() -> void:
	server.empty_node("quarry", 30)
	await client.sign_in()
	_look_at(ALL, 1)
	var quarry := client.map.nodes_in(Rect2i(4, 4, 1, 1))[0]
	assert_eq([quarry.left, quarry.amount], [0, 500])
	assert_almost_eq(quarry.seconds_until_full, 29.0, 0.01)

	line.is_cut = true
	clock.advance(29)
	quarry = client.map.nodes_in(Rect2i(4, 4, 1, 1))[0]
	assert_eq([quarry.left, quarry.seconds_until_full], [500, 0.0])
	assert_eq([quarry.id, quarry.resource_id, quarry.level], ["quarry", "planks", 3])


func test_shows_who_is_there() -> void:
	await client.sign_in()
	var other := server.add_player("Newcomer")
	server.set_profile(other, "second", "gold", "Hello!", "ABC")
	server.set_node("quarry", 120.5, other)
	_look_at(ALL, 1)

	var quarry := client.map.nodes_in(ALL).filter(
		func(node: FourXMapNode) -> bool: return node.id == "quarry"
	)
	assert_eq([quarry[0].left, quarry[0].occupied_by], [120, other])
	var others := client.map.bases_in(ALL).filter(
		func(any: FourXMapBase) -> bool: return not any.is_own
	)
	var base: FourXMapBase = others[0]
	assert_eq(base.id, other)
	assert_eq([base.name, base.avatar, base.frame], ["Newcomer", "second", "gold"])
	assert_eq([base.motto, base.alliance_tag], ["Hello!", "ABC"])


func test_keeps_what_it_knows_without_a_connection() -> void:
	await _play_on(BIG)
	_look_at(_piece(3, 3), 1)
	line.is_cut = true
	for step: int in 20:
		_look_at(_piece(3 + step, 3), 0.5)
	assert_true(client.map.is_known(_piece(3, 3)))

	line.is_cut = false
	line.sent.clear()
	_look_at(_piece(22, 3), 20)
	assert_true(client.map.is_known(_piece(22, 3)))
	assert_lt(_distinct(_columns_and_rows_sent()), 3, "one that nobody needs any more at most")


## What it tries to read in the meantime must not push out what it knows.
func test_forgets_nothing_it_knows_without_a_connection() -> void:
	await _play_on(BIG)
	var known := Rect2i(400, 400, 5 * SIDE, 5 * SIDE)
	_look_at(known, 4)
	line.is_cut = true
	for step: int in 25:
		_look_at(_piece(step, 0), 6)

	assert_true(client.map.is_known(known))


## The player has moved on long before the connection comes back.
func test_forgets_what_it_wanted_to_read_when_the_connection_was_lost() -> void:
	await _play_on(BIG)
	line.is_cut = true
	_look_at(_piece(3, 3), 1)
	_look_at(_piece(9, 9), 20)
	line.is_cut = false
	line.sent.clear()
	_look_at(_piece(9, 9), 16)

	assert_true(client.map.is_known(_piece(9, 9)))
	assert_eq(_distinct(_columns_and_rows_sent()), 1)


func test_a_piece_that_can_not_be_read_does_not_stop_the_others() -> void:
	for status: int in [400, 500, 0]:
		var blind := HalfBlindServer.new(FourXPackFolder.new(PACK_FOLDER), clock)
		blind.status = status
		line.switch_to(blind)
		client.sign_out()
		await client.sign_in()
		line.sent.clear()
		_look_at(ALL, 8)

		assert_false(client.map.is_known(ALL))
		assert_true(client.map.is_known(Rect2i(3, 0, 2, 5)), "after %d" % status)
		assert_lt(line.sent.size(), 14, "and it is not asked for all the time")
		assert_true((await client.upgrade("farm")).ok)


func test_forgets_the_map_of_a_player_who_signs_out() -> void:
	await client.sign_in()
	_look_at(ALL, 1)
	client.sign_out()
	assert_false(client.map.is_known(ALL))
	assert_eq(client.map.bases_in(ALL).size(), 0)
	assert_eq(client.map.home(), Rect2i())

	await client.sign_in()
	assert_false(client.map.is_known(ALL))
	assert_eq(client.map.bases_in(ALL).size(), 0)
	_look_at(ALL, 1)
	var own := client.map.bases_in(ALL).filter(func(base: FourXMapBase) -> bool: return base.is_own)
	assert_eq(own.size(), 1)
	assert_eq(client.map.bases_in(ALL).size(), 2, "the player from before still stands there")


func test_can_sign_out_while_it_reads() -> void:
	await client.sign_in()
	server.answer_delay_seconds = 0.5
	_look_at(ALL, 0.2)
	client.sign_out()
	changes = 0
	clock.advance(2)
	assert_eq(changes, 0)

	server.answer_delay_seconds = 0
	assert_true((await client.sign_in()).ok)
	_look_at(ALL, 1)
	assert_true(client.map.is_known(ALL))


## A base can visit the map of another world.
func test_follows_the_base_to_another_map() -> void:
	line.has_doorbell = true
	await client.sign_in()
	_look_at(ALL, 1)
	server.answer_delay_seconds = 0.3
	clock.advance(10)
	_look_at(ALL, 0.1)
	server._map.world_id = "world-2"
	server._last_player.base.world_id = "world-2"
	server.set_amount("food", 1)
	clock.advance(1)
	assert_false(client.map.is_known(ALL))
	assert_eq(client.map.bases_in(ALL).size(), 0)

	_look_at(ALL, 2)
	assert_true(client.map.is_known(ALL))
	assert_string_starts_with(line.sent[-1].path, "/map?worldId=world-2&")


func _count_change() -> void:
	changes += 1


## A new player on a server whose pack has this map and nothing else of interest.
func _play_on(map: Dictionary) -> void:
	_open(map)
	await client.sign_in()
	line.sent.clear()


func _open(map: Dictionary) -> void:
	var pack := PackInMemory.new(PACK.merged({"map": map}))
	server = FourXFakeServer.new(pack, clock)
	line.switch_to(server)
	client.free()
	sessions = SessionMemory.new()
	client = FourXClient.new(line, pack, sessions, clock)
	add_child_autofree(client)


## Shows an area for a while, like a screen that asks ten times a second.
func _look_at(area: Rect2i, seconds: float) -> void:
	for time: int in roundi(seconds * 10):
		_ask_for_everything(area)
		clock.advance(0.1)


func _ask_for_everything(area: Rect2i) -> void:
	client.map.bases_in(area)
	client.map.spawns_in(area)
	client.map.nodes_in(area)


func _piece(column: int, row: int) -> Rect2i:
	return Rect2i(column * SIDE, row * SIDE, SIDE, SIDE)


## Which pieces were asked for, on a map cut into pieces of `SIDE`. Elsewhere it is only good for
## counting.
func _columns_and_rows_sent() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for request: FourXConnection.Request in line.sent:
		if request.path.begins_with("/map?"):
			var x := request.path.get_slice("&x=", 1).get_slice("&", 0).to_int()
			var y := request.path.get_slice("&y=", 1).get_slice("&", 0).to_int()
			found.append(Vector2i(x, y) / SIDE)
	return found


func _sorted(pieces: Array[Vector2i]) -> Array[Vector2i]:
	var sorted := pieces.duplicate()
	sorted.sort()
	return sorted


func _distinct(pieces: Array[Vector2i]) -> int:
	var found := {}
	for piece: Vector2i in pieces:
		found[piece] = true
	return found.size()


func _upgrade(results: Array[FourXResult]) -> void:
	results.append(await client.upgrade("hall"))
