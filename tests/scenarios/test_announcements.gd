extends "scenario_test.gd"
## Writing to everybody in an alliance, and reading it. They play with the pack that has ranks, for
## a member who may write.

const SECONDS_BETWEEN := 60
const SECONDS_UNTIL_SEEN := 30

var ada: OtherPlayer


func pack_folder() -> String:
	return "res://tests/content_with_ranks"


func test_a_member_reads_what_the_leader_writes() -> void:
	await _start_together()
	await _look(ada.client)
	assert_eq(_texts(ada.client), [])
	assert_true(ada.client.alliance.are_announcements_known())
	assert_true((await client.alliance.announce("\u00a0 Rally\nat eight 😀\ufeff\n")).ok)
	assert_eq(_texts(client), ["Rally\nat eight 😀"])
	assert_true(client.alliance.announcements()[0].is_own)

	# Nobody tells the other one, who goes on looking.
	await pass_time(10)
	await _look(ada.client)
	var rally := ada.client.alliance.announcements()[0]
	assert_eq([rally.text, rally.author_id, rally.is_own], ["Rally\nat eight 😀", _own_id(), false])
	assert_eq(rally.author_name, client.alliance.mine().members[0].name)
	assert_eq(rally.posted_ms, client.alliance.announcements()[0].posted_ms)


func test_refuses_in_the_engines_order() -> void:
	await _start()
	var too_long := "a".repeat(501)
	await _expect_refusal_to_announce(ada.client, "", "NOT_IN_ALLIANCE")
	await _let_in_ada()
	await _expect_refusal_to_announce(ada.client, "", "NOT_PERMITTED")
	await _expect_refusal_to_announce(ada.client, too_long, "NOT_PERMITTED")

	assert_true((await client.alliance.announce("One")).ok)
	for text: String in ["", " \n", "\u3000\ufeff\u2028"]:
		await _expect_refusal_to_announce(client, text, "INVALID_ANNOUNCEMENT_TEXT")
	await _expect_refusal_to_announce(client, too_long, "ANNOUNCEMENT_TOO_LONG")
	await _expect_refusal_to_announce(client, "😀".repeat(501), "ANNOUNCEMENT_TOO_LONG")
	await _expect_refusal_to_announce(client, "Two", "ANNOUNCEMENT_RATE_LIMITED")
	assert_eq(_texts(client), ["One"])


func test_the_longest_text() -> void:
	await _start()
	for text: String in ["a".repeat(500), " " + "😀".repeat(500) + "\n"]:
		assert_eq(client.alliance.missing_for_announcing(text), [])
		assert_true((await client.alliance.announce(text)).ok)
		await pass_time(SECONDS_BETWEEN)
	assert_eq(_texts(client), ["😀".repeat(500), "a".repeat(500)])


func test_all_wait_a_minute_after_anybody() -> void:
	await _start_together()
	assert_true((await client.alliance.set_rank(_id_of(ada), "officer")).ok)
	await _look_later(ada.client)
	assert_eq(ada.client.alliance.missing_for_announcing("One"), [])
	assert_true((await ada.client.alliance.announce("One")).ok)

	# The leader's client hasn't read it yet.
	assert_eq((await client.alliance.announce("Two")).reason, "ANNOUNCEMENT_RATE_LIMITED")
	assert_eq(_texts(client), ["One"])
	await pass_time(59.999)
	await _expect_refusal_to_announce(client, "Two", "ANNOUNCEMENT_RATE_LIMITED")
	assert_eq(client.alliance.missing_for_announcing("Two")[0].needed, 1)
	await pass_time(0.001)
	assert_eq(client.alliance.missing_for_announcing("Two"), [])
	assert_true((await client.alliance.announce("Two")).ok)
	assert_eq(_texts(client), ["Two", "One"])


## Somebody new sees those from before, page by page, and the server keeps 50.
func test_reads_older_ones_page_by_page() -> void:
	await _start()
	for number: int in range(1, 53):
		assert_true((await client.alliance.announce(str(number))).ok)
		await pass_time(SECONDS_BETWEEN)
	assert_eq(_texts(client), _down(52, 3))
	assert_false(client.alliance.has_older_announcements())

	await _let_in_ada()
	await _look(ada.client)
	assert_eq(_texts(ada.client), _down(52, 33))
	assert_true((await ada.client.alliance.older_announcements()).ok)
	assert_eq(_texts(ada.client), _down(52, 13))
	assert_true(ada.client.alliance.has_older_announcements())

	# A new one pushes one from the first page into the second, and the last one out.
	assert_true((await client.alliance.announce("53")).ok)
	await pass_time(10)
	await _look(ada.client)
	assert_true((await ada.client.alliance.older_announcements()).ok)
	assert_eq(_texts(ada.client), _down(53, 4))
	assert_false(ada.client.alliance.has_older_announcements())


func test_leaving_takes_nothing_back() -> void:
	await _start_together()
	await client.alliance.set_rank(_id_of(ada), "officer")
	await _look_later(ada.client)
	assert_true((await ada.client.alliance.announce("One")).ok)
	assert_true((await ada.client.alliance.leave()).ok)
	assert_eq(ada.client.alliance.announcements(), [])

	await _look_later(client)
	await _look(client)
	assert_eq(client.alliance.mine().members.size(), 1)
	await _look(client)
	assert_eq(_texts(client), ["One"])
	assert_ne(client.alliance.announcements()[0].author_name, "")


func test_somebody_who_was_sent_away_reads_no_more() -> void:
	await _start_together()
	await client.alliance.announce("One")
	await pass_time(SECONDS_BETWEEN)
	ada.client.alliance.is_known()
	await _look(ada.client)
	assert_eq(_texts(ada.client), ["One"])
	await pass_time(10)
	assert_true((await client.alliance.kick(_id_of(ada))).ok)
	await _look(ada.client)
	assert_eq(_texts(ada.client), [])
	await pass_time(0)
	assert_null(ada.client.alliance.mine())


func test_the_end_of_an_alliance_deletes_them() -> void:
	await _start()
	await client.alliance.announce("One")
	assert_true((await client.alliance.disband()).ok)
	await pass_time(20)
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	assert_eq(client.alliance.missing_for_announcing("Two"), [])
	assert_true((await client.alliance.announce("Two")).ok)
	assert_eq(_texts(client), ["Two"])


func test_no_lost_answer_writes_twice() -> void:
	await _start()
	line.lost_answers = 2
	start(client.alliance.announce.bind("One"))
	await pass_time(10)
	assert_true(results[-1].ok, results[-1].reason)
	assert_eq(_texts(client), ["One"])


## Two players on the server, and the first one leads an alliance.
func _start() -> void:
	await client.sign_in()
	ada = join()
	await ada.client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await pass_time(1)


func _start_together() -> void:
	await _start()
	await _let_in_ada()


## As a novice, who may not write.
func _let_in_ada() -> void:
	await let_into_alliance(ada, client)
	await _look_later(ada.client)


## Long enough for the client to look for what others did.
func _look_later(player: FourXClient) -> void:
	await pass_time(SECONDS_UNTIL_SEEN)
	player.alliance.is_known()
	await pass_time(0)


func _look(player: FourXClient) -> void:
	player.alliance.announcements()
	await pass_time(0)


## The server refuses for the first thing that the client said was missing.
func _expect_refusal_to_announce(player: FourXClient, text: String, reason: String) -> void:
	var missing := player.alliance.missing_for_announcing(text)
	var result := await player.alliance.announce(text)
	assert_eq([result.reason, reasons(missing).slice(0, 1)], [reason, [reason]])


func _texts(player: FourXClient) -> Array:
	return player.alliance.announcements().map(
		func(announcement: FourXAnnouncement) -> String: return announcement.text
	)


func _down(newest: int, oldest: int) -> Array:
	return range(newest, oldest - 1, -1).map(func(number: int) -> String: return str(number))


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
