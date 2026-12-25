extends "../support/client_test.gd"
## The rankings on the fake server, asked without what the client makes of them.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")
const Uuid := preload("res://addons/4x_client/shared/uuid.gd")

const SECONDS_IN_EVENT := 100
const FREEZE_DELAY := 35
const SECONDS_PER_DAY := 24 * 3600

var event_id: String
var ada: String
var bob: String


func pack_folder() -> String:
	return "res://tests/content_with_rankings"


func before_each() -> void:
	super()
	await client.sign_in()
	event_id = server.add_event("race")
	ada = server.add_player("Ada")
	bob = server.add_player("Bob")


func test_with_as_many_points_the_first_one_to_have_them_is_first() -> void:
	server.set_event_points(event_id, 5, bob)
	server.skip(1)
	server.set_event_points(event_id, 5, ada)
	assert_eq(await _ranked(), [bob, ada])
	server.set_event_points(event_id, 6, ada)
	assert_eq(await _ranked(), [ada, bob])
	server.set_event_points(event_id, 5, ada)
	assert_eq(await _ranked(), [bob, ada])


func test_at_the_same_moment_the_lower_id_is_first() -> void:
	server.set_event_points(event_id, 5, bob)
	server.set_event_points(event_id, 5, ada)
	var ids := [ada, bob]
	ids.sort()

	assert_eq(await _ranked(), ids)


func test_without_points_nobody_is_in_it() -> void:
	server.set_event_points(event_id, 5, bob)
	server.set_event_points(event_id, 0, bob)
	server.set_event_points(event_id, 0)

	assert_eq(await _ranked(), [])


func test_a_page_goes_on_behind_its_cursor() -> void:
	for index: int in 51:
		server.set_event_points(event_id, 100 - index, server.add_player())
	server.set_event_points(event_id, 20, ada)
	var first := await _read()
	var entries: Array = first.entries
	assert_eq([entries.size(), first.me], [50, null])
	var next: String = first.next
	server.set_event_points(event_id, 1000, bob)
	var second := await _read("&after=" + next.uri_encode())

	entries = second.entries
	assert_eq(
		entries.map(func(entry: Dictionary) -> Array: return [entry.rank, entry.points]),
		[[52.0, 50.0], [53.0, 20.0]]
	)
	assert_eq([second.next], [null])


func test_a_full_page_can_be_the_last_one() -> void:
	for index: int in 50:
		server.set_event_points(event_id, 5, server.add_player())
	assert_eq([(await _read()).next], [null])
	server.set_event_points(event_id, 5, ada)
	assert_ne([(await _read()).next], [null])


func test_points_of_another_client_are_their_own() -> void:
	var other := add_player(server)
	await other.client.sign_in()
	server.set_event_points(event_id, 5, sessions.find_session("line").base_id)
	server.set_event_points(event_id, 6)
	client.events.all()
	other.client.events.all()
	clock.advance(0)

	assert_eq(client.events.all()[0].points, 5)
	assert_eq(other.client.events.all()[0].points, 6)
	assert_eq((await _ranked()).size(), 2)


func test_final_is_final() -> void:
	server.set_event_points(event_id, 5, ada)
	server.skip(SECONDS_IN_EVENT + FREEZE_DELAY)
	var view := await _read()
	assert_eq([view.final, view.finalizedAt is String], [true, true])
	server.set_event_points(event_id, 9, bob)

	assert_eq(await _ranked(), [ada])


## The base is paid for the event before the player comes back.
func test_what_was_scored_before_an_event_closed_unseen_counts() -> void:
	server.add_build("hall", 50)
	server.skip(SECONDS_IN_EVENT + 60)

	assert_eq(await _ranked(), [sessions.find_session("line").base_id])


func test_a_deleted_player_keeps_the_place() -> void:
	server.set_event_points(event_id, 5)
	var base_id := sessions.find_session("line").base_id
	assert_true((await client.account.delete()).ok)
	server.skip(15 * SECONDS_PER_DAY)
	client.sign_out()
	await client.sign_in()

	assert_eq(await _ranked(), [base_id])


## The build ends while nobody plays, and the event still runs when the account goes.
func test_a_deletion_counts_what_was_not_saved_yet() -> void:
	# The other event would save the base when it becomes final.
	server.skip(SECONDS_IN_EVENT + FREEZE_DELAY)
	event_id = server.add_event("race", 0, 20 * SECONDS_PER_DAY)
	var base_id := sessions.find_session("line").base_id
	assert_true((await client.account.delete()).ok)
	server.add_build("hall", 50)
	server.skip(15 * SECONDS_PER_DAY)
	client.sign_out()
	await client.sign_in()

	assert_eq(await _ranked(), [base_id])


func test_refuses_like_the_engine() -> void:
	var here := "/leaderboard?worldId=" + server._map.world_id
	assert_eq(await _code("/events/%s%s" % [Uuid.random(), here]), "UNKNOWN_EVENT")
	assert_eq(await _code("/events/race" + here), "BAD_REQUEST")
	var known := "/events/%s%s" % [event_id, here]
	assert_eq(await _code(known + "&after=5"), "BAD_REQUEST")
	assert_eq(await _code(known + "&baseId=" + ada), "NOT_FOUND")
	assert_true((await _ask(known)).is_ok(), "nobody has to say who asks")


func test_capital_letters_make_no_difference_in_an_id() -> void:
	server.set_event_points(event_id, 5)
	var own_id := sessions.find_session("line").base_id
	var ids := [event_id, server._map.world_id, own_id]
	var path := "/events/%s/leaderboard?worldId=%s&baseId=%s"
	var view := (await _ask(path % ids)).body
	assert_eq([view.eventId, view.me.id], [event_id, own_id])
	var in_capitals := ids.map(func(id: String) -> String: return id.to_upper())

	assert_eq((await _ask(path % in_capitals)).body, view)


func test_points_can_be_given_with_an_id_in_capital_letters() -> void:
	var other := add_player(server)
	await other.client.sign_in()
	var own_id := sessions.find_session("line").base_id
	server.set_event_points(event_id.to_upper(), 9, own_id)

	assert_eq(await _ranked(), [own_id])


func test_says_when_nobody_can_have_the_points() -> void:
	server.set_event_points(Uuid.random(), 5, ada)
	server.set_event_points(event_id, 5, Uuid.random())

	assert_push_error("The fake server has no base")
	assert_push_error("or no event")


## The ids, the best first.
func _ranked() -> Array:
	var view := await _read()
	var entries: Array = view.entries
	return entries.map(func(entry: Dictionary) -> String: return entry.id)


func _read(more: String = "") -> Dictionary:
	var own_id := sessions.find_session("line").base_id
	var path := (
		"/events/%s/leaderboard?scope=personal&worldId=%s&baseId=%s%s"
		% [event_id, server._map.world_id, own_id, more]
	)
	return (await _ask(path)).body


func _code(path: String) -> String:
	return (await _ask(path)).code()


func _ask(path: String) -> FourXConnection.Answer:
	var request := RequestScript.read(path)
	request.token = line.sent[-1].token
	return await server.send(request)
