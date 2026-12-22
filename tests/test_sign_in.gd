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
	assert_eq(_sent(), ["POST /accounts", "POST /bases"])
	assert_eq(client.amount_of("food"), 100)
	assert_eq(client.level_of("hall"), 1)
	assert_eq(news, ["changed"])


func test_continues_after_a_restart() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	clock.advance(7)
	client.free()
	line.sent.clear()

	var restarted := make_client()
	var result := await restarted.sign_in()

	assert_true(result.ok)
	assert_eq(_sent().size(), 1)
	assert_string_starts_with(_sent()[0], "GET /bases/")
	assert_eq(restarted.builds()[0].building_id, "barracks")
	assert_almost_eq(restarted.time_left(restarted.builds()[0]), 8.0, 0.01)


func test_finds_the_base_again_when_the_game_was_closed_while_founding_it() -> void:
	server.answer_delay_seconds = 1
	@warning_ignore("missing_await")
	_sign_in(client)
	clock.advance(1)
	line.lost_answers = 1
	clock.advance(1)
	assert_eq(_sent(), ["POST /accounts", "POST /bases"])
	client.free()

	server.answer_delay_seconds = 0
	var restarted := make_client()
	var result := await restarted.sign_in()

	assert_true(result.ok)
	assert_eq(_sent(), ["POST /accounts", "POST /bases", "POST /bases"])
	assert_eq(line.sent[1].key, line.sent[2].key)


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
	assert_eq(_sent(), ["POST /accounts", "POST /bases"])


func test_signing_in_again_changes_nothing() -> void:
	await client.sign_in()
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_eq(_sent(), ["POST /accounts", "POST /bases"])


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
	var session := Session.new("a token from before")
	session.base_id = "some-base"
	sessions.save_session("line", session)

	var result := await client.sign_in()
	assert_eq(result.reason, "UNAUTHORIZED")
	assert_false(client.is_signed_in())
	assert_not_null(sessions.find_session("line"))

	client.sign_out()
	result = await client.sign_in()
	assert_true(result.ok)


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
	first.answer(201, {"token": "secret"})
	first.answer(201, BaseViews.EMPTY)

	var second := ScriptedConnection.new()
	var restarted := _make_client_on(second)
	@warning_ignore("missing_await")
	_sign_in(restarted)
	assert_eq(second.sent[0].path, "/bases/base-1")
	assert_eq(second.sent[0].token, "secret")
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
	connection.answer(201, {"token": "t"})
	connection.answer(201, {"id": "base-1", "shape": "round"})

	assert_eq(results[0].reason, FourXResult.ANSWER_UNREADABLE)
	assert_ne(results[0].message, "")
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


## A client that chooses by itself where it keeps the session.
func _make_client_on(connection: FourXConnection) -> FourXClient:
	var made := FourXClient.new(connection, FourXPackFolder.new(PACK_FOLDER), null, clock)
	add_child_autofree(made)
	return made


func _upgrade(building_id: String, results: Array[FourXResult]) -> void:
	results.append(await client.upgrade(building_id))


func _sent() -> Array[String]:
	var found: Array[String] = []
	for request: FourXConnection.Request in line.sent:
		found.append("%s %s" % [request.method, request.path])
	return found
