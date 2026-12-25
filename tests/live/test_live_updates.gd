extends "../support/client_test.gd"
## When the client has a line for live updates, and what it makes of what comes on it. The test says
## itself what that is.

const LiveUpdates := preload("res://addons/4x_client/live/live_updates.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const NO_CODE := 1006
## What Godot makes of the codes for a server that stops and for one that is in trouble.
const PROTOCOL_ERROR := 1002
const SERVER_STOPS := 1012
const TRY_AGAIN_LATER := 1013

const ORDINARY := "/accounts/me"
const HOURS := 3600.0


func before_each() -> void:
	super()
	line.has_live_updates = true
	line.is_live_by_hand = true
	await client.sign_in()


func test_opens_a_line_once_the_player_is_in() -> void:
	assert_eq(line.listened.size(), 1)
	var request := line.listened[0]
	assert_eq(request.path, "/live?baseId=" + sessions.find_session("line").base_id)
	assert_eq(request.token, line.sent[-1].token)
	assert_eq(request.app, client.app)
	assert_true(line.is_listening())


func test_has_none_before_the_player_is_in() -> void:
	_stand()
	var other := make_client()
	other.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(60)
	assert_eq(line.listened.size(), 1)


func test_waits_longer_after_every_line_that_does_not_come_about() -> void:
	var longest := 1.0
	var shares: Array[float] = []
	for attempt: int in 12:
		line.live.end(NO_CODE)
		var share := _seconds_until_next() / longest
		assert_between(share, 0.45, 1.1)
		shares.append(share)
		longest = minf(longest * 2, LiveUpdates.LONGEST_PAUSE_SECONDS)
	assert_eq(longest, LiveUpdates.LONGEST_PAUSE_SECONDS)
	shares.sort()
	assert_gt(shares[-1] - shares[0], 0.05, "a part of every pause is up to chance")


func test_goes_on_waiting_longer_when_lines_break_right_away() -> void:
	for attempt: int in 5:
		line.live.tell("hello")
		clock.advance(LiveUpdates.STANDS_AFTER_SECONDS - 1)
		line.live.end(SERVER_STOPS)
		_seconds_until_next()
	line.live.tell("hello")
	line.live.end(NO_CODE)
	assert_gt(_seconds_until_next(), 10.0)


func test_waits_a_moment_only_after_a_line_that_stood() -> void:
	for attempt: int in 5:
		line.live.end(NO_CODE)
		_seconds_until_next()
	for code: int in [NO_CODE, SERVER_STOPS, TRY_AGAIN_LATER, PROTOCOL_ERROR, 1000]:
		_stand()
		line.live.end(code)
		assert_between(_seconds_until_next(), 0.4, 1.1)


func test_gives_up_a_line_that_says_nothing() -> void:
	var silent := line.live
	clock.advance(LiveUpdates.LONGEST_OPENING_SECONDS - 1)
	assert_false(silent.is_over)
	clock.advance(3)
	assert_true(silent.is_over)
	assert_eq(line.listened.size(), 2)

	line.live.tell("hello")
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 2, "one that has said hello can be silent for long")


## Another client of the session has the place. The two would throw each other out forever.
func test_does_not_come_back_by_itself_after_another_line_took_the_place() -> void:
	_stand()
	line.sent.clear()
	line.live.end(LiveUpdates.REPLACED)
	clock.advance(2 * HOURS)
	assert_eq(line.listened.size(), 1)
	assert_eq(line.sent_to(ORDINARY).size(), 0)

	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(2)
	assert_eq(line.listened.size(), 2, "but the player can")


func test_never_opens_one_again_after_a_fault_of_its_own() -> void:
	line.live.end(LiveUpdates.MESSAGE_SENT)
	assert_push_warning("4x-client gets no live updates: the server closed the line with 1008.")
	clock.advance(HOURS)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


func test_never_opens_one_again_after_too_big_a_message() -> void:
	line.live.end(LiveUpdates.MESSAGE_TOO_BIG)
	assert_push_warning("1009")
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


## It happens every 15 minutes.
func test_gets_a_new_token_when_the_old_one_has_run_out() -> void:
	_stand()
	server.skip(900)
	line.sent.clear()
	news.clear()
	line.live.end(LiveUpdates.TOKEN_EXPIRED)
	clock.advance(2)

	assert_eq(line.sent_to("/auth/refresh").size(), 1)
	assert_eq(line.sent_to("/auth/sign-in").size(), 0)
	assert_eq(line.listened.size(), 2)
	assert_ne(line.listened[1].token, line.listened[0].token)
	assert_eq(line.listened[1].token, line.sent[-1].token)
	assert_eq([news, ended], [[], []])


## Another request was faster.
func test_asks_for_no_token_when_there_is_a_new_one() -> void:
	_stand()
	server.skip(900)
	await client.upgrade("farm")
	line.sent.clear()
	line.live.end(LiveUpdates.TOKEN_EXPIRED)
	clock.advance(2)
	assert_eq(line.sent.size(), 0)
	assert_eq(line.listened.size(), 2)
	assert_ne(line.listened[1].token, line.listened[0].token)


func test_tells_why_the_session_has_ended() -> void:
	_stand()
	server.end_session("signed-in-elsewhere")
	line.live.end(LiveUpdates.SESSION_ENDED)
	assert_eq(ended, ["signed-in-elsewhere"])
	assert_false(client.is_signed_in())

	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


## What the secret undoes without the player, such as a lost answer to a refresh, it undoes here.
func test_goes_on_with_a_new_session_where_other_requests_would() -> void:
	_stand()
	server.end_session("refresh-reuse")
	line.live.end(LiveUpdates.SESSION_ENDED)
	clock.advance(2)
	assert_eq(ended, [])
	assert_true(client.is_signed_in())
	assert_eq(line.listened.size(), 2)
	assert_ne(line.listened[1].token, line.listened[0].token)


## Only the server's answer to an ordinary request can end a session.
func test_no_end_of_a_line_ends_a_session_that_goes_on() -> void:
	for code: int in [NO_CODE, 1000, 1002, 3000, 4001, 4002, 4003, 4999]:
		line.live.end(code)
		_seconds_until_next()
	assert_eq(ended, [])
	assert_true(client.is_signed_in())
	assert_eq(line.sent_to("/auth/sign-in").size(), 1)


## The reason of a refusal can't be seen.
func test_finds_out_why_a_line_was_refused() -> void:
	server.end_session("ban")
	line.live.end(NO_CODE)
	clock.advance(2)
	assert_true(client.is_signed_in(), "the secret started a new session")
	server.end_session("sign-out-everywhere")
	line.live.end(NO_CODE)
	clock.advance(3)
	assert_eq(ended, ["sign-out-everywhere"])


## A line that isn't let in says nothing about the connection, so the next request does.
func test_waits_for_the_connection() -> void:
	_stand()
	line.is_cut = true
	line.live.end(NO_CODE)
	clock.advance(600)
	assert_eq(line.listened.size(), 2)
	line.is_cut = false
	clock.advance(20)
	assert_eq(line.listened.size(), 3)
	assert_eq(ended, [])


func test_asks_once_however_often_the_player_comes_back_without_a_connection() -> void:
	_stand()
	line.is_cut = true
	for time: int in 5:
		client.notification(NOTIFICATION_APPLICATION_PAUSED)
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(30)
	line.sent.clear()
	line.is_cut = false
	clock.advance(20)
	assert_eq(line.sent_to(ORDINARY).size(), 1)
	assert_eq(line.listened.size(), 2)


## The server says every time to come back in two seconds. A phone that shows nothing would ask it
## on and on.
func test_asks_a_busy_server_less_and_less() -> void:
	_stand()
	line.busy_path = ORDINARY
	line.live.end(NO_CODE)
	clock.advance(2)
	line.live.end(NO_CODE)
	line.sent.clear()
	clock.advance(600)
	assert_between(line.sent_to(ORDINARY).size(), 30, 150)
	assert_eq(line.listened.size(), 2)

	line.busy_path = ""
	assert_lt(_seconds_until_next(), LiveUpdates.LONGEST_PAUSE_SECONDS + 1)
	assert_eq(ended, [])


## A request more would hold up what the player waits for.
func test_waits_for_the_token_that_another_request_is_getting() -> void:
	# The old one is refused after 0.4 seconds and the new one is there after 0.8. The pause ends
	# in between, or a little later.
	line.seconds_back = 0.4
	for time: int in 8:
		_stand()
		server.skip(900)
		var token := client._courier.access.token
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(0.5)
		assert_eq(client._courier.access.token, "")
		clock.advance(5)
		assert_eq(line.listened.size(), time + 2)
		assert_ne(line.listened[-1].token, token)
	assert_eq(line.sent_to(ORDINARY).size(), 0)


## Another request can have just lost it.
func test_gets_a_token_first_when_there_is_none() -> void:
	_stand()
	client._courier.access.token = ""
	line.live.end(NO_CODE)
	clock.advance(2)
	assert_eq(line.listened.size(), 2)
	assert_ne(line.listened[1].token, "")


func test_the_next_player_does_not_wait_for_the_failures_of_the_last() -> void:
	for attempt: int in 8:
		line.live.end(NO_CODE)
		_seconds_until_next()
	client.sign_out()
	await client.sign_in()
	line.live.tell("hello")
	line.live.end(NO_CODE)
	assert_lt(_seconds_until_next(), 1.1)


## The next line waits for what it needs, and not for what another request can bring.
func test_needs_no_request_of_its_own_while_the_player_does_something() -> void:
	_stand()
	server.skip(900)
	line.live.end(LiveUpdates.TOKEN_EXPIRED)
	await client.upgrade("farm")
	clock.advance(2)
	assert_eq(line.sent_to(ORDINARY).size(), 0)
	assert_eq(line.listened.size(), 2)
	assert_ne(line.listened[1].token, line.listened[0].token)


func test_a_player_who_signs_out_leaves_none_behind() -> void:
	_stand()
	client.sign_out()
	assert_false(line.is_listening())
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


func test_a_player_can_sign_out_before_the_next_one() -> void:
	line.live.end(NO_CODE)
	client.sign_out()
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


func test_a_player_can_sign_out_while_the_token_is_checked() -> void:
	line.is_cut = true
	line.live.end(NO_CODE)
	clock.advance(1.5)
	assert_eq(line.sent[-1].path, ORDINARY)
	client.sign_out()
	line.sent.clear()
	clock.advance(HOURS)
	assert_eq(line.sent, [])
	line.is_cut = false
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


func test_the_next_player_has_a_line_of_their_own() -> void:
	_stand()
	client.sign_out()
	await client.sign_in()
	assert_eq(line.listened.size(), 2)
	assert_ne(line.listened[1].path, line.listened[0].path)
	assert_true(line.is_listening())


func test_a_freed_client_leaves_none_behind() -> void:
	_stand()
	var held: WeakRef = weakref(client._live)
	client.free()
	assert_false(line.is_listening())
	assert_true(held.get_ref() == null)
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


func test_a_client_can_be_freed_before_the_next_one() -> void:
	line.live.end(NO_CODE)
	client.free()
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


func test_a_client_can_be_freed_while_the_token_is_checked() -> void:
	server.answer_delay_seconds = 1
	line.live.end(NO_CODE)
	clock.advance(1.2)
	assert_eq(line.sent[-1].path, ORDINARY)
	assert_true(line.is_waiting())
	client.free()
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)


func test_an_app_in_the_background_has_none() -> void:
	_stand()
	client.notification(NOTIFICATION_APPLICATION_PAUSED)
	assert_false(line.is_listening())
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 1)

	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(2)
	assert_eq(line.listened.size(), 2)
	assert_true(line.is_listening())


func test_opens_none_when_the_player_comes_in_while_the_app_is_in_the_background() -> void:
	client.sign_out()
	client.notification(NOTIFICATION_APPLICATION_PAUSED)
	await client.sign_in()
	assert_eq(line.listened.size(), 1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(2)
	assert_eq(line.listened.size(), 2)


## Its connection is mostly dead, and nobody says so.
func test_opens_another_one_after_a_sleep() -> void:
	_stand()
	var before := line.live
	let_phone_sleep(600)
	clock.advance(7)
	assert_true(before.is_over)
	assert_eq(line.listened.size(), 2)
	line.live.tell("hello")
	clock.advance(60)
	assert_eq(line.listened.size(), 2)


## The app says that it is back, and the clock shows that it was away.
func test_opens_one_for_every_sleep() -> void:
	_stand()
	let_phone_sleep(600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(2)
	line.live.tell("hello")
	clock.advance(60)
	assert_eq(line.listened.size(), 2)


## Else the first try after every long sleep would be in vain.
func test_has_a_token_that_works_before_it_opens_one_after_a_sleep() -> void:
	_stand()
	let_phone_sleep(HOURS)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(2)
	assert_eq(line.listened.size(), 2)
	assert_ne(line.listened[1].token, line.listened[0].token)


func test_an_app_that_is_too_old_has_none() -> void:
	client.app = FourXApp.new(FourXApp.ANDROID, "1.0.0")
	_stand()
	server.set_min_version(FourXApp.ANDROID, "2.0.0")
	line.live.end(NO_CODE)
	clock.advance(2)
	assert_eq(line.listened.size(), 2, "a line that stood says nothing about it")

	line.live.end(NO_CODE)
	clock.advance(3)
	assert_true(client.is_update_required())
	assert_true(client.is_signed_in())
	clock.advance(HOURS)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(HOURS)
	assert_eq(line.listened.size(), 2)


func test_closes_the_line_when_the_app_turns_out_to_be_too_old() -> void:
	client.app = FourXApp.new(FourXApp.ANDROID, "1.0.0")
	_stand()
	server.set_min_version(FourXApp.ANDROID, "2.0.0")
	assert_eq((await client.upgrade("farm")).reason, "CLIENT_UPDATE_REQUIRED")
	clock.advance(0)
	assert_false(line.is_listening())


func test_a_connection_without_lines_is_asked_for_nothing_more() -> void:
	client.sign_out()
	line.has_live_updates = false
	await client.sign_in()
	line.sent.clear()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(2)
	assert_eq(line.sent_to(ORDINARY).size(), 0)
	clock.advance(HOURS)
	assert_eq(line.sent_to(ORDINARY).size(), 0)


func test_reads_the_base_after_a_hello() -> void:
	clock.advance(1)
	line.sent.clear()
	line.live.tell("hello")
	clock.advance(1)
	assert_eq(_paths(), [_base_path()])


## What changed after the client read it and before the server listened for it is told by nobody.
func test_misses_nothing_between_the_first_read_and_the_hello() -> void:
	client.alliance.mine()
	clock.advance(1)
	server.set_amount("planks", 77)
	server.add_alliance(sessions.find_session("line").base_id, "The Hall", "HALL")
	line.live.tell("hello")
	assert_eq(await _seen_after(1), "The Hall")
	assert_eq(client.amount_of("planks"), 77)


func test_reads_the_inbox_after_a_hello_when_a_screen_shows_it() -> void:
	_stand()
	client.reports.all()
	clock.advance(1)
	server.add_report("base.attacked")
	client.reports.all()
	clock.advance(1)
	assert_eq(client.reports.all().size(), 0)

	line.live.tell("hello")
	clock.advance(1)
	client.reports.all()
	clock.advance(1)
	assert_eq(client.reports.all().size(), 1)


func test_reads_only_what_a_screen_asks_for() -> void:
	clock.advance(1)
	line.sent.clear()
	for kind: String in ["alliance", "member.joined", "member.left", "announcement.posted"]:
		line.live.tell(kind)
		clock.advance(2)
	assert_eq(_paths(), [])

	client.alliance.mine()
	clock.advance(0)
	assert_eq(_paths(), [_base_path() + "/alliance"])


func test_reads_what_the_news_are_about() -> void:
	_look_at_everything()
	var alliance := _base_path() + "/alliance"
	var reads := {
		"alliance": [alliance, alliance + "/requests", alliance + "/announcements"],
		"member.joined": [alliance, alliance + "/requests"],
		"member.left": [alliance, alliance + "/requests"],
		"announcement.posted": [alliance + "/announcements"],
		"rally.created": [],
		"something.new": [],
	}
	for kind: String in reads:
		line.sent.clear()
		line.live.tell(kind)
		clock.advance(0.5)
		_look_at_everything()
		var expected: Array = reads[kind]
		assert_eq(_paths(), expected, kind)
		clock.advance(1)


func test_does_not_stumble_over_what_it_does_not_know() -> void:
	clock.advance(1)
	line.sent.clear()
	for message: Dictionary in [{}, {"type": null}, {"type": 4}, {"type": ["hello"]}, {"a": 1}]:
		line.live.tell_message(message)
	clock.advance(10)
	assert_eq(_paths(), [])


func test_reads_once_for_many_messages_in_one_moment() -> void:
	_look_at_everything()
	line.sent.clear()
	line.live.tell("hello")
	for number: int in 50:
		line.live.tell("member.joined")
		line.live.tell("announcement.posted")
	for step: int in 4:
		clock.advance(0.25)
		_look_at_everything()
	for path: String in ["", "/alliance", "/alliance/announcements"]:
		assert_eq(line.sent_to(_base_path() + path).size(), 1, path)


func test_reads_once_a_second_at_most() -> void:
	_look_at_everything()
	line.sent.clear()
	for step: int in 100:
		line.live.tell("member.joined")
		clock.advance(0.1)
		client.alliance.mine()
	assert_between(line.sent_to("/alliance").size(), 9, 11)


## The clients of all servers get it at once.
func test_reads_again_at_a_moment_of_its_own_after_a_resync() -> void:
	_stand()
	var moments: Array[float] = []
	for round_number: int in 12:
		line.sent.clear()
		for number: int in 5:
			line.live.tell("resync")
		var seconds := 0.0
		while line.sent.is_empty() and seconds < 10:
			clock.advance(0.1)
			seconds += 0.1
		moments.append(seconds)
		clock.advance(10)
		assert_eq(_paths(), [_base_path()], "and only once")
	moments.sort()
	assert_lt(moments[-1], 5.6)
	assert_gt(moments[-1] - moments[0], 1.0)


## A server in trouble sends one after the other.
func test_a_resync_is_not_put_off_by_the_next_one() -> void:
	_stand()
	for time: int in 10:
		line.sent.clear()
		for step: int in 60:
			line.live.tell("resync")
			clock.advance(0.1)
		assert_between(line.sent_to(_base_path()).size(), 1, 6)


func test_a_hello_makes_the_resync_before_it_needless() -> void:
	_stand()
	line.sent.clear()
	line.live.tell("resync")
	line.live.tell("hello")
	clock.advance(10)
	assert_eq(_paths(), [_base_path()])


func test_tells_nothing_more_of_a_line_that_is_gone() -> void:
	_stand()
	line.sent.clear()
	line.live.tell("resync")
	line.live.tell("hello")
	client.notification(NOTIFICATION_APPLICATION_PAUSED)
	clock.advance(10)
	assert_eq(_paths(), [])


## A game may do anything when it hears something, also leave.
func test_can_be_signed_out_by_what_it_reads() -> void:
	clock.advance(1)
	client.base_changed.connect(client.sign_out)
	line.live.tell("alliance")
	line.live.tell("hello")
	clock.advance(10)
	assert_false(client.is_signed_in())
	assert_false(line.is_listening())


func _stand(seconds: float = 60) -> void:
	line.live.tell("hello")
	clock.advance(seconds)


## How long it takes until the next line is opened.
func _seconds_until_next() -> float:
	var count := line.listened.size()
	var seconds := 0.0
	while line.listened.size() == count and seconds < HOURS:
		clock.advance(0.05)
		seconds += 0.05
	return seconds


func _look_at_everything() -> void:
	if not client.alliance.mine():
		server.add_alliance(sessions.find_session("line").base_id, "The Hall", "HALL")
		client.alliance.is_known()
		clock.advance(0)
	client.alliance.requests()
	client.alliance.announcements()
	clock.advance(0)


## The name of the alliance that a screen shows, which asks all the time.
func _seen_after(seconds: float) -> String:
	for step: int in 10:
		clock.advance(seconds / 10)
		client.alliance.mine()
	return client.alliance.mine().name if client.alliance.mine() else ""


func _base_path() -> String:
	return "/bases/" + sessions.find_session("line").base_id


func _paths() -> Array[String]:
	var paths: Array[String] = []
	for request: RequestScript in line.sent:
		paths.append(request.path)
	return paths
