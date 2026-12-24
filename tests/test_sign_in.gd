extends "support/client_test.gd"

const BaseViews := preload("support/base_views.gd")
const PackInMemory := preload("support/pack_in_memory.gd")
const ScriptedConnection := preload("support/scripted_connection.gd")
const Session := preload("res://addons/4x_client/session/session.gd")


## A session that is there and can't be read, like a damaged file.
class DamagedSession:
	extends "res://addons/4x_client/session/session_memory.gd"

	func find_session(_address: String) -> Session:
		return null


func test_founds_a_base_the_first_time() -> void:
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_true(client.is_signed_in())
	assert_eq(_sent(), ["POST /auth/sign-in", "POST /bases"])
	assert_eq(client.amount_of("food"), 100)
	assert_eq(client.level_of("hall"), 1)
	assert_eq(news, ["changed"])


func test_continues_after_a_restart() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	clock.advance(7)
	line.sent.clear()

	restart()
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_eq(_sent().size(), 2)
	assert_eq(_sent()[0], "POST /auth/refresh")
	assert_string_starts_with(_sent()[1], "GET /bases/")
	assert_eq(client.builds()[0].building_id, "barracks")
	assert_almost_eq(client.time_left(client.builds()[0]), 8.0, 0.01)


## The base that arrives is from before the sleep.
func test_notices_a_sleep_while_signing_in() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	restart()
	line.seconds_back = 1
	@warning_ignore("missing_await")
	_sign_in(client)
	clock.advance(1.5)
	assert_string_starts_with(_sent()[-1], "GET /bases/")
	let_phone_sleep(3600)
	clock.advance(0.5)
	assert_true(client.is_signed_in())
	assert_eq(finished(), [])

	line.seconds_back = 0
	clock.advance(5)
	assert_eq(finished(), ["storehouse 1"])


func test_finds_the_base_again_when_the_game_was_closed_while_founding_it() -> void:
	server.answer_delay_seconds = 1
	@warning_ignore("missing_await")
	_sign_in(client)
	clock.advance(1)
	line.lost_answers = 1
	clock.advance(1)
	assert_eq(_sent(), ["POST /auth/sign-in", "POST /bases"])

	restart()
	server.answer_delay_seconds = 0
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_eq(_sent().slice(2), ["POST /auth/refresh", "POST /bases"])
	assert_eq(line.sent[1].key, line.sent[3].key)


## The secret is stored before the server hears of it.
func test_is_the_same_player_when_the_game_was_closed_while_signing_in() -> void:
	line.lost_answers = 1
	@warning_ignore("missing_await")
	_sign_in(client)
	restart()
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_eq(_sent(), ["POST /auth/sign-in", "POST /auth/sign-in", "POST /bases"])
	assert_eq(_body_of(line.sent[0]), _body_of(line.sent[1]))


## The answer to the founding never arrived, and the engine looks for room before it sees the base.
func test_finds_its_base_on_a_full_map() -> void:
	var connection := ScriptedConnection.new()
	var player := _make_new_player_on(connection)
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_sign_in(player, results)
	connection.answer(201, {"accessToken": "a", "refreshToken": "b"})
	connection.answer(409, {"error": "MAP_FULL"})
	assert_eq(connection.sent[-1].path, "/accounts/me/bases")
	connection.answer(200, {"bases": [{"baseId": "base-1"}]})
	assert_eq(connection.sent[-1].path, "/bases/base-1")
	connection.answer(200, BaseViews.EMPTY)

	assert_true(results[0].ok)


func test_says_when_the_map_has_no_room_for_a_new_player() -> void:
	var connection := ScriptedConnection.new()
	var player := _make_new_player_on(connection)
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_sign_in(player, results)
	connection.answer(201, {"accessToken": "a", "refreshToken": "b"})
	connection.answer(409, {"error": "MAP_FULL"})
	connection.answer(200, {"bases": []})

	assert_eq(results[0].reason, "MAP_FULL")


func test_shares_a_sign_in_that_is_under_way() -> void:
	server.answer_delay_seconds = 1
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_sign_in(client, results)
	@warning_ignore("missing_await")
	_sign_in(client, results)
	clock.advance(2)

	assert_eq(results.size(), 2)
	assert_true(results[0].ok and results[1].ok)
	assert_eq(_sent(), ["POST /auth/sign-in", "POST /bases"])


func test_signing_in_again_changes_nothing() -> void:
	await client.sign_in()
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_eq(_sent(), ["POST /auth/sign-in", "POST /bases"])


func test_gives_up_without_a_connection_and_can_try_again() -> void:
	line.is_cut = true
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_sign_in(client, results)
	clock.advance(30)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_false(client.is_signed_in())
	assert_false(client.is_online())

	line.is_cut = false
	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(news, ["lost", "restored", "changed"])


func test_does_not_replace_a_player_the_server_has_forgotten() -> void:
	var session := Session.new()
	session.base_id = "some-base"
	sessions.save_session("line", session)

	var result := await client.sign_in()
	assert_eq(result.reason, "NOT_FOUND")
	assert_false(client.is_signed_in())
	assert_not_null(sessions.find_session("line"))

	client.sign_out()
	result = await client.sign_in()
	assert_true(result.ok)


## From here it looks like a deletion, and there is no way back either.
func test_does_not_replace_a_player_on_a_server_that_lost_everybody() -> void:
	await client.sign_in()
	server = FourXFakeServer.new(FourXPackFolder.new(PACK_FOLDER), clock)
	line.switch_to(server)
	restart()

	assert_eq((await client.sign_in()).reason, FourXResult.ACCOUNT_DELETED)
	assert_not_null(sessions.find_session("line"))


func test_does_not_replace_a_player_whose_session_is_damaged() -> void:
	await client.sign_in()
	var session := sessions.find_session("line")
	sessions = DamagedSession.new()
	sessions.save_session("line", session)
	line.sent.clear()

	var restarted := make_client()
	var result := await restarted.sign_in()
	assert_eq(result.reason, FourXResult.SESSION_UNREADABLE)
	assert_eq(line.sent.size(), 0)

	restarted.sign_out()
	result = await restarted.sign_in()
	assert_true(result.ok)


func test_continues_after_a_restart_on_a_real_connection() -> void:
	var first := ScriptedConnection.new()
	@warning_ignore("missing_await")
	_sign_in(_make_client_on(first))
	first.answer(201, {"accessToken": "access-1", "refreshToken": "refresh-1"})
	first.answer(201, BaseViews.EMPTY)

	var second := ScriptedConnection.new()
	var restarted := _make_client_on(second)
	@warning_ignore("missing_await")
	_sign_in(restarted)
	assert_eq(_body_of(second.sent[0]), {"refreshToken": "refresh-1"})
	second.answer(200, {"accessToken": "access-2", "refreshToken": "refresh-2"})
	assert_eq(second.sent[1].path, "/bases/base-1")
	assert_eq(second.sent[1].token, "access-2")
	restarted.sign_out()


func test_starts_over_after_signing_out() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	var build := client.builds()[0]
	client.sign_out()
	assert_false(client.is_signed_in())
	assert_eq(client.builds().size(), 0)
	assert_eq(client.time_left(build), 0.0)

	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.builds().size(), 0)
	assert_eq(client.amount_of("wood"), 300)


func test_signing_out_ends_what_is_on_its_way() -> void:
	await client.sign_in()
	server.answer_delay_seconds = 1
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_upgrade("barracks", results)
	client.sign_out()
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)

	news.clear()
	clock.advance(60)
	assert_eq(news, [])


## A game can sign in again as soon as an order has ended.
func test_signing_out_keeps_who_signs_in_during_it() -> void:
	await client.sign_in()
	server.answer_delay_seconds = 1
	@warning_ignore("missing_await")
	_start_over_after_an_order()
	client.sign_out()
	clock.advance(5)

	assert_true(client.is_signed_in())
	assert_not_null(sessions.find_session("line"))


func test_signing_out_ends_a_sign_in() -> void:
	server.answer_delay_seconds = 1
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_sign_in(client, results)
	client.sign_out()
	clock.advance(5)

	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_false(client.is_signed_in())
	assert_null(sessions.find_session("line"))


func test_a_freed_client_leaves_no_part_behind() -> void:
	await client.sign_in()
	var parts := _hold_parts_weakly()
	client.free()

	assert_gt(parts.size(), 0)
	for part: String in parts:
		assert_true(parts[part].get_ref() == null, "%s is still there" % part)


## A screen can still hold a part, and through it the connection.
func test_a_freed_client_gives_up_what_is_on_its_way() -> void:
	await client.sign_in()
	var part := client.quests
	server.is_reachable = false
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	part.is_known()
	clock.advance(1)
	client.free()
	line.sent.clear()
	clock.advance(600)
	server.is_reachable = true
	clock.advance(600)

	assert_eq(_sent(), [])
	assert_false(part.is_known())


func test_ends_when_the_player_continues_on_another_phone() -> void:
	await client.sign_in()
	server.end_session()
	var result := await client.upgrade("barracks")

	assert_eq(result.reason, "SESSION_REVOKED")
	assert_eq(ended, ["signed-in-elsewhere"])
	assert_false(client.is_signed_in())
	assert_eq(client.amount_of("wood"), 0)

	line.sent.clear()
	clock.advance(3600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(line.sent.size(), 0)

	result = await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.amount_of("wood"), 300)
	assert_eq(ended.size(), 1)


## A game may answer the signal right away, for example when the player has a button for it.
func test_can_sign_in_again_as_soon_as_the_session_ended() -> void:
	await client.sign_in()
	var results: Array[FourXResult] = []
	client.session_ended.connect(_sign_in.bind(client, results).unbind(1))
	server.end_session()
	await client.upgrade("barracks")
	clock.advance(0)

	assert_true(results[0].ok)
	assert_true(client.is_signed_in())


func test_tells_a_banned_player_so() -> void:
	var connection := ScriptedConnection.new()
	var other := FourXClient.new(
		connection, FourXPackFolder.new(PACK_FOLDER), SessionMemory.new(), clock
	)
	add_child_autofree(other)
	other.session_ended.connect(func(reason: String) -> void: ended.append(reason))
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_sign_in(other, results)
	connection.answer(201, {"accessToken": "access-1", "refreshToken": "refresh-1"})
	connection.answer(201, BaseViews.EMPTY)
	assert_true(results[0].ok)

	clock.sleep(60)
	clock.advance(5)
	connection.answer(401, {"error": "SESSION_REVOKED", "reason": "ban"})
	connection.answer(403, {"error": "ACCOUNT_BANNED"})
	assert_eq(ended, ["ACCOUNT_BANNED"])

	@warning_ignore("missing_await")
	_sign_in(other, results)
	connection.answer(403, {"error": "ACCOUNT_BANNED"})
	assert_eq(results[1].reason, "ACCOUNT_BANNED")
	assert_eq(ended.size(), 1)


func test_does_not_start_with_a_pack_it_can_not_read() -> void:
	var broken := FourXClient.new(line, PackInMemory.new({"resources": []}), sessions, clock)
	add_child_autofree(broken)
	var result := await broken.sign_in()

	assert_eq(result.reason, FourXResult.PACK_UNREADABLE)
	assert_eq(result.message, "buildings should be a list")
	assert_eq(line.sent.size(), 0)


func test_says_when_it_can_not_read_the_answer() -> void:
	var connection := ScriptedConnection.new()
	var other := FourXClient.new(
		connection, FourXPackFolder.new(PACK_FOLDER), SessionMemory.new(), clock
	)
	add_child_autofree(other)
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_sign_in(other, results)
	connection.answer(201, {"accountId": "a"})
	assert_eq(results[0].reason, FourXResult.ANSWER_UNREADABLE)

	for body: Dictionary in [{"shape": "round"}, {"id": "base-1", "shape": "round"}]:
		@warning_ignore("missing_await")
		_sign_in(other, results)
		connection.answer(201, {"accessToken": "access-1", "refreshToken": "refresh-1"})
		connection.answer(201, body)
		assert_eq(results[-1].reason, FourXResult.ANSWER_UNREADABLE)
		assert_ne(results[-1].message, "")
		assert_false(other.is_signed_in())


func test_knows_nothing_about_the_base_before_signing_in() -> void:
	assert_eq(client.resource_ids(), ["food", "wood", "planks", "gems"])
	assert_eq(client.amount_of("food"), 0)
	assert_eq(client.level_of("hall"), 0)
	assert_eq(client.builds().size(), 0)
	assert_eq(reasons(client.missing_for_upgrade("hall")), [FourXResult.NOT_SIGNED_IN])
	assert_eq(reasons(client.missing_for_training("guard", 1)), [FourXResult.NOT_SIGNED_IN])

	var result := await client.upgrade("hall")
	assert_eq(result.reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(line.sent.size(), 0)


## Starts without waiting, so that the test can go on.
func _sign_in(player: FourXClient, results: Array[FourXResult] = []) -> void:
	results.append(await player.sign_in())


## A player who has never played on this phone.
func _make_new_player_on(connection: FourXConnection) -> FourXClient:
	var made := FourXClient.new(
		connection, FourXPackFolder.new(PACK_FOLDER), SessionMemory.new(), clock
	)
	add_child_autofree(made)
	return made


## A client that chooses by itself where it keeps the session.
func _make_client_on(connection: FourXConnection) -> FourXClient:
	var made := FourXClient.new(connection, FourXPackFolder.new(PACK_FOLDER), null, clock)
	add_child_autofree(made)
	return made


## Every part of the client, by its name. In a function of its own, because a test holds what it has
## named until it ends.
func _hold_parts_weakly() -> Dictionary[String, WeakRef]:
	var parts: Dictionary[String, WeakRef] = {}
	for property: Dictionary in client.get_property_list():
		var part_name: String = property.name
		if client.get(part_name) is FourXPart:
			parts[part_name] = weakref(client.get(part_name))
	return parts


func _upgrade(building_id: String, results: Array[FourXResult]) -> void:
	results.append(await client.upgrade(building_id))


func _body_of(request: FourXConnection.Request) -> Dictionary:
	return request.body


## Without the VIP level, which is read as soon as the player is in.
func _sent() -> Array[String]:
	var found: Array[String] = []
	for request: FourXConnection.Request in line.sent:
		if not request.path.ends_with("/vip"):
			found.append("%s %s" % [request.method, request.path])
	return found


func _start_over_after_an_order() -> void:
	await client.upgrade("barracks")
	await client.sign_in()
