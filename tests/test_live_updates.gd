extends "support/client_test.gd"
## Two players in an alliance, each with a phone that hears at once what the other one does. A
## screen asks four times a second, and no question of its own would find it so soon.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

## By then every question has been asked again.
const PASSED_BY_ASKING := 40.0

var ada: OtherPlayer


func before_each() -> void:
	super()
	line.has_live_updates = true
	await client.sign_in()
	ada = await _join()
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	await _play(2)


func pack_folder() -> String:
	return "res://tests/content_for_three"


func test_shows_at_once_who_was_let_in() -> void:
	assert_null(ada.client.alliance.mine())
	var id := client.alliance.mine().id
	assert_true((await ada.client.alliance.ask_to_join(id)).ok)
	await _play(3)
	assert_eq(ada.client.alliance.asked(), id)

	assert_true((await client.alliance.approve(_id_of(ada))).ok)
	await _play(1)
	assert_eq(ada.client.alliance.mine().name, "The Hall")
	assert_eq(ada.client.alliance.asked(), "")
	assert_true(ada.client.alliance.is_ally(_own_id()))


func test_shows_at_once_who_came_and_went() -> void:
	await _let_in(ada)
	var bob := await _join()
	await _let_in(bob)
	await _play(1)
	for player: FourXClient in [client, ada.client, bob.client]:
		assert_eq(player.alliance.mine().members.size(), 3)

	await _play(3)
	assert_true((await bob.client.alliance.leave()).ok)
	await _play(1)
	assert_eq(client.alliance.mine().members.size(), 2)
	assert_eq(ada.client.alliance.mine().members.size(), 2)


func test_shows_at_once_who_was_sent_away() -> void:
	await _let_in(ada)
	var bob := await _join()
	await _let_in(bob)
	await _play(3)

	assert_true((await client.alliance.kick(_id_of(bob))).ok)
	await _play(1)
	assert_null(bob.client.alliance.mine())
	assert_eq(ada.client.alliance.mine().members.size(), 2)


func test_shows_at_once_that_the_alliance_is_gone() -> void:
	await _let_in(ada)
	await _play(3)
	assert_true((await client.alliance.disband()).ok)
	await _play(1)
	assert_null(ada.client.alliance.mine())
	assert_true(ada.client.alliance.is_known())


func test_shows_at_once_what_was_written() -> void:
	await _let_in(ada)
	await _play(3)
	assert_true((await client.alliance.announce("Rally at eight")).ok)
	await _play(1)
	assert_eq(_texts(ada.client), ["Rally at eight"])

	# In the minute after it nobody asks, because there can't be another one.
	await _play(60)
	assert_true((await client.alliance.announce("Now")).ok)
	await _play(1)
	assert_eq(_texts(ada.client), ["Now", "Rally at eight"])


func test_says_once_that_something_changed() -> void:
	await _let_in(ada)
	await _play(3)
	var changes: Array[int] = [0]
	ada.client.alliance.changed.connect(func() -> void: changes[0] += 1)
	assert_true((await client.alliance.announce("Rally")).ok)
	await _play(1)
	assert_eq(changes[0], 1)


## What another player does in the alliance changes nothing in the base.
func test_a_member_more_is_one_small_read() -> void:
	await _let_in(ada)
	await _play(5)
	ada.line.sent.clear()
	var bob := await _join()
	await _let_in(bob)
	await _play(0.9)
	assert_eq(ada.line.sent_to("/alliance").size(), 1)
	var others := ada.line.sent.filter(
		func(request: RequestScript) -> bool: return not request.path.contains("/alliance")
	)
	assert_eq(others, [])


func test_a_phone_that_shows_nothing_reads_nothing() -> void:
	await _let_in(ada)
	await _play(3)
	ada.line.sent.clear()
	assert_true((await client.alliance.announce("Rally")).ok)
	var bob := await _join()
	await _let_in(bob)
	clock.advance(5)
	assert_eq(ada.line.sent, [])

	await _play(0.5)
	assert_eq(_texts(ada.client), ["Rally"])
	assert_eq(ada.client.alliance.mine().members.size(), 3)


func test_finds_the_same_by_asking() -> void:
	ada.line.has_live_updates = false
	restart_other(ada)
	await ada.client.sign_in()
	await _let_in(ada)
	assert_true((await client.alliance.announce("Rally")).ok)
	await _play(PASSED_BY_ASKING)
	assert_eq(ada.client.alliance.mine().name, "The Hall")
	assert_eq(_texts(ada.client), ["Rally"])
	assert_false(ada.line.is_listening())


## Nobody notices at first, and until then the phone finds it by asking.
func test_a_line_that_is_dead_loses_only_time() -> void:
	await _let_in(ada)
	await _play(3)
	ada.line.is_cut = true
	assert_true((await client.alliance.announce("Rally")).ok)
	await _play(1)
	ada.line.is_cut = false
	await _play(PASSED_BY_ASKING)
	assert_eq(_texts(ada.client), ["Rally"])


func test_catches_up_after_the_line_was_gone() -> void:
	await _let_in(ada)
	await _play(3)
	ada.line.is_cut = true
	ada.line.live.end(1006)
	await _play(1)
	assert_true((await client.alliance.announce("Rally")).ok)
	var bob := await _join()
	await _let_in(bob)
	ada.line.is_cut = false
	ada.client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _play(2)
	assert_true(ada.line.is_listening())
	assert_eq(_texts(ada.client), ["Rally"])
	assert_eq(ada.client.alliance.mine().members.size(), 3)


func test_has_a_line_for_as_long_as_somebody_plays() -> void:
	for minute: int in 50:
		clock.advance(60)
	assert_true(line.is_listening())
	assert_eq([ended, ada.ended], [[], []])
	# The first one, and another one for every token.
	assert_eq(line.listened.size(), 4)
	assert_eq(line.sent_to("/auth/sign-in").size(), 1)


## Every phone of a player who has the game open twice.
func test_clients_of_one_session_leave_each_other_alone() -> void:
	var others: Array[FourXClient] = []
	for number: int in 3:
		var other_line := Line.new(server, clock)
		other_line.has_live_updates = true
		var other := _make_client(other_line, sessions, [], [])
		# With the same session, and without starting one: the others would be signed out.
		other._courier.access = client._courier.access
		other._live.start(_own_id())
		others.append(other)
		clock.advance(1)
	for minute: int in 10:
		clock.advance(60)
	assert_eq(server._live.count(), 3, "two of them, and the other player's")
	assert_eq(line.listened.size(), 1)
	assert_false(line.is_listening())


func test_leaves_nothing_behind_on_the_server() -> void:
	assert_eq(server._live.count(), 2)
	ada.client.sign_out()
	assert_eq(server._live.count(), 1)
	client.free()
	assert_eq(server._live.count(), 0)


func test_a_session_that_is_over_shows_at_once() -> void:
	server.end_session("signed-in-elsewhere")
	clock.advance(1)
	assert_eq(ada.ended, ["signed-in-elsewhere"])
	assert_eq(ended, [])


func _join() -> OtherPlayer:
	var other := add_player(server)
	other.line.has_live_updates = true
	await other.client.sign_in()
	return other


func _let_in(player: OtherPlayer) -> void:
	assert_true((await player.client.alliance.ask_to_join(client.alliance.mine().id)).ok)
	assert_true((await client.alliance.approve(_id_of(player))).ok)


## Time passes, with a screen of the alliance on every phone.
func _play(seconds: float) -> void:
	for step: int in ceili(seconds * 4):
		for player: FourXClient in [client, ada.client]:
			_show(player)
		clock.advance(0.25)
	for child: Node in get_children():
		if child is FourXClient:
			var player: FourXClient = child
			_show(player)
	clock.advance(0)


func _show(player: FourXClient) -> void:
	player.alliance.mine()
	player.alliance.announcements()


func _texts(player: FourXClient) -> Array[String]:
	var texts: Array[String] = []
	for announcement: FourXAnnouncement in player.alliance.announcements():
		texts.append(announcement.text)
	return texts


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
