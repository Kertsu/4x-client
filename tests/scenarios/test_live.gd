extends "scenario_test.gd"
## What the server tells by itself, over a line that stays open. On the engine that is a WebSocket,
## and what one player does goes through its database to the other one's.
##
## The line lives in real time and everything else by the clock of the test, so a scenario waits
## until the news are here and only then lets a second pass. By its own questions, the client would
## find them after ten seconds or more.

const REPLACED := 4000
const LONGEST_PAUSE_MS := 5000

var ada: OtherPlayer


func before_each() -> void:
	await super()
	# The pauses before a new line are up to chance, and the base has other amounts after another one.
	seed(1)
	line.has_live_updates = true
	await client.sign_in()
	ada = join()
	ada.line.has_live_updates = true
	await ada.client.sign_in()
	await _until_heard(line, ["hello"])
	await _until_heard(ada.line, ["hello"])
	await client.alliance.found("The Hall", "HALL")
	await _until_heard(line, ["hello", "alliance"])
	await _look(1)


func test_being_let_in_shows_at_once() -> void:
	var id := client.alliance.mine().id
	assert_true((await ada.client.alliance.ask_to_join(id)).ok)
	await _look(1)
	assert_eq(ada.client.alliance.asked(), id)

	assert_true((await client.alliance.approve(_id_of(ada))).ok)
	await _until_heard(ada.line, ["hello", "alliance"])
	await _look(1)
	assert_eq(ada.client.alliance.mine().name, "The Hall")
	assert_true(ada.client.alliance.is_ally(_id_of_first()))


func test_what_others_do_shows_at_once() -> void:
	await let_into_alliance(ada, client)
	await _until_heard(ada.line, ["hello", "alliance"])
	await _look(2)
	assert_true((await client.alliance.announce("Rally at eight")).ok)
	await _until_heard(ada.line, ["hello", "alliance", "announcement.posted"])
	await _look(1)
	assert_eq(ada.client.alliance.announcements()[0].text, "Rally at eight")

	assert_true((await ada.client.alliance.leave()).ok)
	await _until_heard(
		line, ["hello", "alliance", "member.joined", "announcement.posted", "member.left"]
	)
	await _look(1)
	assert_eq(client.alliance.mine().members.size(), 1)
	assert_null(ada.client.alliance.mine())


func test_being_sent_away_shows_at_once() -> void:
	await let_into_alliance(ada, client)
	await _until_heard(ada.line, ["hello", "alliance"])
	await _look(2)
	assert_not_null(ada.client.alliance.mine())
	assert_true((await client.alliance.kick(_id_of(ada))).ok)
	await _until_heard(ada.line, ["hello", "alliance", "alliance"])
	await _look(1)
	assert_null(ada.client.alliance.mine())


func test_the_end_of_the_alliance_shows_at_once() -> void:
	await let_into_alliance(ada, client)
	await _until_heard(ada.line, ["hello", "alliance"])
	await _look(2)
	assert_true((await client.alliance.disband()).ok)
	await _until_heard(ada.line, ["hello", "alliance", "alliance"])
	await _look(1)
	assert_null(ada.client.alliance.mine())


## Every 15 minutes, and the player sees nothing of it.
func test_a_token_that_runs_out_is_nothing_new() -> void:
	ada.client.sign_out()
	# The engine sets a timer in real time for what a token has left when the line is opened.
	skip(897)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _until_opened(2)
	await _until_heard(line, ["hello"])
	skip(5)
	await _until(func() -> bool: return not line.is_listening())

	await _until_opened(3)
	assert_ne(line.listened[2].token, line.listened[1].token)
	await _until_heard(line, ["hello"])
	await pass_time(1)
	assert_eq(ended, [])
	assert_eq(client.alliance.mine().name, "The Hall")


func test_going_on_with_another_phone_ends_the_session_at_once() -> void:
	var phone := join()
	var session := sessions.find_session("line")
	session.refresh_token = ""
	phone.sessions.save_session("line", session)
	assert_true((await phone.client.sign_in()).ok)
	await _until(func() -> bool: return not client.is_signed_in())
	assert_eq(ended, ["signed-in-elsewhere"])
	assert_true(phone.client.is_signed_in())


## A session has room for two lines on a server.
func test_a_third_line_of_a_session_takes_the_place_of_the_first() -> void:
	var others: Array[FourXConnection.LiveLine] = []
	var codes: Array[int] = []
	line.live.ended.connect(func(code: int) -> void: codes.append(code))
	for number: int in 2:
		others.append(server.listen(line.listened[0]))
		await _until_open(others[-1])
	await _until(func() -> bool: return not codes.is_empty())
	assert_eq(codes, [REPLACED])
	await pass_time(60)
	assert_eq(line.listened.size(), 1)
	for other: FourXConnection.LiveLine in others:
		other.close()


## Lets time pass, but no longer than until the client opens its line number `count`. The hello
## comes in that moment then, however long it takes in real time.
func _until_opened(count: int) -> void:
	var end_ms := clock.ticks_ms() + LONGEST_PAUSE_MS
	await until_answered()
	while line.listened.size() < count and clock.ring_next_alarm(end_ms):
		await until_answered()
	assert_eq(line.listened.size(), count)


## Waits until as many messages have come on the line `on`, and holds them against `kinds`.
func _until_heard(on: Line, kinds: Array[String]) -> void:
	await _until(func() -> bool: return on.heard().size() >= kinds.size())
	assert_eq(on.heard(), kinds)


func _until_open(opened: FourXConnection.LiveLine) -> void:
	var told: Array[Dictionary] = []
	opened.told.connect(func(message: Dictionary) -> void: told.append(message))
	await _until(func() -> bool: return not told.is_empty())


## In real time. On the fake server everything has happened by then.
func _until(condition: Callable) -> void:
	await pass_time(0)
	var give_up_ms := Time.get_ticks_msec() + LONGEST_ANSWER_MS
	while not condition.call() and Time.get_ticks_msec() < give_up_ms:
		await get_tree().process_frame
	await until_answered()


## Time passes with a screen of the alliance on both phones.
func _look(seconds: int) -> void:
	for step: int in seconds * 2:
		for player: FourXClient in [client, ada.client]:
			player.alliance.mine()
			player.alliance.announcements()
		await pass_time(0.5)
	for player: FourXClient in [client, ada.client]:
		player.alliance.mine()
		player.alliance.announcements()
	await pass_time(0)


func _id_of_first() -> String:
	return sessions.find_session("line").base_id


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
