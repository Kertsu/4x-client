extends "support/client_test.gd"
## A game frees its client, for example to go back to a title screen, and makes a new one. What the
## old one still had on its way comes late, or the old one signs out only then. Sessions are in
## files, as in a real game, so both clients have the same ones.

const Session := preload("res://addons/4x_client/session/session.gd")
const SessionFiles := preload("res://addons/4x_client/session/session_files.gd")

const FOLDER := "user://test_old_client"

## Longer than a token works.
const TOKEN_LIFE := 1000.0
## The server takes a refresh token a second time for less than this.
const RETRY := 40.0

var files: SessionFiles
var old: FourXClient
var old_line: Line
var results: Array[FourXResult]


func before_each() -> void:
	super()
	files = SessionFiles.new(FOLDER)
	results = []
	old_line = line
	old = _open(old_line)
	line = Line.new(server, clock)


func after_each() -> void:
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)


func test_a_late_token_does_not_replace_a_new_player() -> void:
	await old.sign_in()
	var old_base := _stored().base_id
	_let_a_token_be_late()
	old.free()
	var next := _open(line)
	next.sign_out()
	assert_true((await next.sign_in()).ok)
	var new_base := _stored().base_id
	assert_ne(new_base, old_base)

	_let_it_arrive()
	assert_eq(_stored().base_id, new_base)
	assert_eq(await _base_after_a_restart(next), new_base)


func test_a_late_token_does_not_bring_back_who_signed_out() -> void:
	await old.sign_in()
	_let_a_token_be_late()
	old.free()
	_open(line).sign_out()

	_let_it_arrive()
	assert_false(files.has_session("line"))


func test_the_next_start_leads_to_the_same_base() -> void:
	await old.sign_in()
	var base_id := _stored().base_id
	for wait: float in [0.0, RETRY]:
		_let_a_token_be_late()
		old.free()
		_let_it_arrive()
		clock.advance(wait)

		old = _open(old_line)
		assert_true((await old.sign_in()).ok)
		assert_eq(_stored().base_id, base_id)


## The one of the new client is the only one that works.
func test_a_late_token_does_not_replace_a_newer_one() -> void:
	await old.sign_in()
	_let_a_token_be_late()
	old.free()
	assert_true((await _open(line).sign_in()).ok)
	var newer := _stored().refresh_token

	_let_it_arrive()
	assert_eq(_stored().refresh_token, newer)


func test_a_late_refusal_does_not_take_a_newer_token_away() -> void:
	await old.sign_in()
	server.end_session()
	_let_a_token_be_late()
	old.free()
	assert_true((await _open(line).sign_in()).ok)
	var newer := _stored().refresh_token
	assert_ne(newer, "")

	_let_it_arrive()
	assert_eq(_stored().refresh_token, newer)


## A client goes only at the end of a frame after `queue_free()`, so both can be there for a moment.
func test_a_client_that_is_about_to_go_does_not_replace_a_new_player() -> void:
	await old.sign_in()
	_let_a_token_be_late()
	var next := _open(line)
	next.sign_out()
	await next.sign_in()
	var new_base := _stored().base_id

	_let_it_arrive()
	assert_true(results[0].ok, "the old one has its token")
	assert_eq(_stored().base_id, new_base)


func test_a_client_that_is_about_to_go_does_not_replace_a_new_player_when_refused() -> void:
	await old.sign_in()
	server.end_session()
	_let_a_token_be_late()
	var next := _open(line)
	next.sign_out()
	await next.sign_in()
	var new_base := _stored().base_id

	_let_it_arrive()
	assert_eq(results[0].reason, "SESSION_REVOKED")
	assert_eq(_stored().base_id, new_base)
	assert_ne(_stored().refresh_token, "")


func test_a_client_that_is_about_to_go_does_not_bring_back_who_signed_out() -> void:
	await old.sign_in()
	_let_a_token_be_late()
	_open(line).sign_out()

	_let_it_arrive()
	assert_true(results[0].ok, "the old one has its token")
	assert_false(files.has_session("line"))


## Late is the very first token of the old one, and then the base that it founds.
func test_a_sign_in_under_way_does_not_bring_back_who_signed_out() -> void:
	for requests: int in [1, 2]:
		old = _open(old_line)
		old_line.sent.clear()
		old_line.seconds_back = 5
		_start(old.sign_in)
		clock.advance(5 * requests - 4)
		assert_eq(old_line.sent.size(), requests)
		_open(line).sign_out()

		clock.advance(10)
		assert_true(old.is_signed_in())
		assert_false(files.has_session("line"))


## Else a guest who frees some room while they play would lose their base with the game's end. A
## folder in the place of the new file stands in for a full phone.
func test_a_session_that_could_not_be_stored_at_first_is_stored_later() -> void:
	var path := FOLDER.path_join("line.json.new")
	DirAccess.make_dir_recursive_absolute(path)
	old_line.seconds_back = 5
	_start(old.sign_in)
	assert_push_error("can't store the session")
	assert_false(files.has_session("line"))
	DirAccess.remove_absolute(path)
	clock.advance(11)
	assert_true(results[0].ok)
	var base_id := _stored().base_id

	old_line.seconds_back = 0
	assert_eq(await _base_after_a_restart(old), base_id)


## Here the phone is full until the player is in: for the secret, the token and the base.
func test_a_session_that_could_not_be_stored_at_all_is_stored_with_the_next_token() -> void:
	var path := FOLDER.path_join("line.json.new")
	DirAccess.make_dir_recursive_absolute(path)
	assert_true((await old.sign_in()).ok)
	assert_push_error_count(3)
	assert_false(files.has_session("line"))
	DirAccess.remove_absolute(path)
	var base_id := old._base().id

	_let_a_token_be_late()
	_let_it_arrive()
	assert_eq(_stored().base_id, base_id)
	assert_eq(await _base_after_a_restart(old), base_id)


func test_a_base_that_is_founded_late_does_not_replace_a_new_player() -> void:
	old_line.seconds_back = 5
	_start(old.sign_in)
	clock.advance(6)
	assert_eq(old_line.sent.size(), 2)
	var next := _open(line)
	next.sign_out()
	await next.sign_in()
	var new_base := _stored().base_id

	clock.advance(5)
	assert_true(results[0].ok)
	assert_eq(_stored().base_id, new_base)


## The phone has lost the id of the base, and the server the key it was founded with.
func test_a_base_that_is_found_late_does_not_replace_a_new_player() -> void:
	await old.sign_in()
	var stored := _stored()
	stored.base_id = ""
	stored.founding_key = "another"
	files.save_session("line", stored)
	old.free()
	old = _open(old_line)
	old_line.sent.clear()
	old_line.seconds_back = 5
	_start(old.sign_in)
	clock.advance(11)
	assert_eq(old_line.sent[-1].path, "/accounts/me/bases")
	var next := _open(line)
	next.sign_out()
	await next.sign_in()
	var new_base := _stored().base_id

	clock.advance(10)
	assert_true(results[0].ok)
	assert_eq(_stored().base_id, new_base)


func test_signing_out_late_does_not_remove_a_new_player() -> void:
	await old.sign_in()
	var old_base := _stored().base_id
	var next := _open(line)
	var new_base := await _start_over(next)
	assert_ne(new_base, old_base)

	old.sign_out()
	assert_false(old.is_signed_in())
	assert_true(next.is_signed_in())
	assert_eq(await _base_after_a_restart(next), new_base)


func test_signing_out_twice_does_not_remove_a_new_player() -> void:
	await old.sign_in()
	old.sign_out()
	assert_false(files.has_session("line"))
	var new_base := await _start_over(_open(line))

	old.sign_out()
	assert_eq(_stored().base_id, new_base)


func test_a_client_that_never_signed_in_removes_only_who_was_there_before() -> void:
	await old.sign_in()
	var title := _open(line)
	title.sign_out()
	assert_false(files.has_session("line"))
	var new_base := await _start_over(_open(line))

	title.sign_out()
	assert_eq(_stored().base_id, new_base)


func test_a_client_that_never_signed_in_does_not_remove_who_came_after_it() -> void:
	await old.sign_in()
	var title := _open(line)
	var new_base := await _start_over(_open(line))

	title.sign_out()
	assert_eq(_stored().base_id, new_base)
	assert_true((await title.sign_in()).ok)
	assert_eq(_stored().base_id, new_base)


func test_signing_out_late_after_the_session_ended_does_not_remove_a_new_player() -> void:
	await old.sign_in()
	server.end_session()
	await old.upgrade("barracks")
	assert_false(old.is_signed_in())
	var new_base := await _start_over(_open(line))

	old.sign_out()
	assert_eq(_stored().base_id, new_base)


func test_signing_out_after_a_refusal_starts_over() -> void:
	_store_a_forgotten_player()
	assert_eq((await old.sign_in()).reason, "NOT_FOUND")
	old.sign_out()
	assert_false(files.has_session("line"))
	assert_true((await old.sign_in()).ok)


func test_signing_out_late_after_a_refusal_does_not_remove_a_new_player() -> void:
	_store_a_forgotten_player()
	assert_eq((await old.sign_in()).reason, "NOT_FOUND")
	var new_base := await _start_over(_open(line))

	old.sign_out()
	assert_eq(_stored().base_id, new_base)


## Nobody can tell whose it is.
func test_signing_out_removes_a_session_that_can_not_be_read() -> void:
	await old.sign_in()
	_damage_the_file()
	old.sign_out()
	assert_false(files.has_session("line"))
	assert_true((await old.sign_in()).ok)


func test_signing_out_after_a_damaged_session_starts_over() -> void:
	await old.sign_in()
	_damage_the_file()
	old.free()
	old = _open(old_line)
	assert_eq((await old.sign_in()).reason, FourXResult.SESSION_UNREADABLE)
	old.sign_out()
	assert_true((await old.sign_in()).ok)


func test_signing_out_late_after_a_damaged_session_does_not_remove_a_new_player() -> void:
	await old.sign_in()
	_damage_the_file()
	old.free()
	old = _open(old_line)
	assert_eq((await old.sign_in()).reason, FourXResult.SESSION_UNREADABLE)
	var new_base := await _start_over(_open(line))

	old.sign_out()
	assert_eq(_stored().base_id, new_base)


## Late is the very first token, and then the base.
func test_signing_out_while_signing_in_removes_the_own_player() -> void:
	for requests: int in [1, 2]:
		_let_a_sign_in_be_late(requests)
		assert_true(files.has_session("line"))
		old.sign_out()
		assert_eq(results[-1].reason, FourXResult.NO_ANSWER)
		assert_false(files.has_session("line"))

		clock.advance(10)
		assert_false(old.is_signed_in())
		assert_false(files.has_session("line"))


func test_signing_out_before_the_first_token_does_not_remove_a_new_player() -> void:
	await _sign_out_late_while_signing_in(1)


func test_signing_out_before_the_base_does_not_remove_a_new_player() -> void:
	await _sign_out_late_while_signing_in(2)


## The other one plays on until it is closed, and doesn't bring the player back.
func test_signing_out_with_the_same_player_leaves_the_other_client_in() -> void:
	await old.sign_in()
	var next := _open(line)
	assert_true((await next.sign_in()).ok)
	next.sign_out()
	assert_false(files.has_session("line"))
	assert_true(old.is_signed_in())

	_let_a_token_be_late()
	_let_it_arrive()
	assert_false(files.has_session("line"))


## The server refuses an order, because its token has run out, and gives a new token. That is on its
## way for a while. The order waits for it, so it holds what the client needs to take it.
func _let_a_token_be_late() -> void:
	let_phone_sleep(TOKEN_LIFE)
	old_line.sent.clear()
	server.answer_delay_seconds = 1
	_start(func() -> FourXResult: return await old.profile.set_avatar("second"))
	clock.advance(1)
	old_line.seconds_back = 5
	clock.advance(1)
	server.answer_delay_seconds = 0
	assert_eq(old_line.sent.size(), 2)
	assert_eq(old_line.sent[1].path, "/auth/refresh")


func _let_it_arrive() -> void:
	old_line.seconds_back = 0
	clock.advance(6)
	assert_false(old_line.is_waiting())


## Somebody signs out and in again with `next`. Gives the new base.
func _start_over(next: FourXClient) -> String:
	next.sign_out()
	assert_true((await next.sign_in()).ok)
	return _stored().base_id


## Signs the old client in until so many requests have left. The answer to the last one is late.
func _let_a_sign_in_be_late(requests: int) -> void:
	old = _open(old_line)
	old_line.sent.clear()
	old_line.seconds_back = 5
	_start(old.sign_in)
	clock.advance(5 * requests - 4)
	assert_eq(old_line.sent.size(), requests)


func _sign_out_late_while_signing_in(requests: int) -> void:
	_let_a_sign_in_be_late(requests)
	var new_base := await _start_over(_open(line))
	old.sign_out()
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(_stored().base_id, new_base)

	clock.advance(10)
	assert_eq(_stored().base_id, new_base)


func _store_a_forgotten_player() -> void:
	var session := Session.new()
	session.base_id = "some-base"
	files.save_session("line", session)


func _damage_the_file() -> void:
	var file := FileAccess.open(FOLDER.path_join("line.json"), FileAccess.WRITE)
	file.store_string('{"guestSecret": 7')
	file.close()


func _base_after_a_restart(open: FourXClient) -> String:
	open.free()
	assert_true((await _open(line).sign_in()).ok)
	return _stored().base_id


func _stored() -> Session:
	return files.find_session("line")


## A client like in a game that has just made it.
func _open(own_line: Line) -> FourXClient:
	var pack := FourXPackFolder.new(pack_folder())
	var made := FourXClient.new(own_line, pack, SessionFiles.new(FOLDER), clock)
	add_child_autofree(made)
	return made


## Doesn't wait, so that the test can go on.
func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
