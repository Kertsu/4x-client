extends "scenario_test.gd"
## Two players who write in the chat of their world and in that of their alliance. The pack asks for
## 10 seconds between two messages in the world, and keeps 60 there. In an alliance it asks for the
## second level of the hall and VIP level 1.

const WORLD := FourXChat.WORLD
const ALLIANCE := FourXChat.ALLIANCE

const SECONDS_BETWEEN := 10
const SECONDS_UNTIL_OLD := 3

var ada: OtherPlayer


func test_two_players_talk_in_their_world() -> void:
	await _start()
	client.profile.name()
	await _look(client, WORLD)
	assert_true(client.chat.is_known(WORLD))
	assert_eq(_texts(client, WORLD), [])
	assert_true((await client.chat.post(WORLD, "\u00a0 Hello\nall 😀\ufeff\n")).ok)
	assert_eq(_texts(client, WORLD), ["Hello\nall 😀"])
	assert_true(client.chat.messages(WORLD)[0].is_own)

	await _look(ada.client, WORLD)
	var hello := ada.client.chat.messages(WORLD)[0]
	assert_eq([hello.seq, hello.text, hello.is_own], [1, "Hello\nall 😀", false])
	assert_eq([hello.author_id, hello.author_name], [_own_id(), client.profile.name()])
	assert_true((await ada.client.chat.post(WORLD, "Hi")).ok)
	assert_eq(_texts(ada.client, WORLD), ["Hello\nall 😀", "Hi"])
	await pass_time(SECONDS_UNTIL_OLD)
	await _look(client, WORLD)
	assert_eq(_texts(client, WORLD), ["Hello\nall 😀", "Hi"])


## A message keeps the name and the looks of its author.
func test_a_message_shows_its_author_as_they_were() -> void:
	await _start()
	client.profile.name()
	await pass_time(0)
	await client.chat.post(WORLD, "One")
	assert_true((await client.profile.set_avatar("second")).ok)
	assert_true((await client.profile.set_frame("border")).ok)
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	await pass_time(SECONDS_BETWEEN)
	await client.chat.post(WORLD, "Two")

	var looks := client.chat.messages(WORLD).map(
		func(message: FourXChatMessage) -> Array:
			return [message.author_avatar, message.author_frame, message.author_tag]
	)
	assert_eq(looks, [["first", "", ""], ["second", "border", "HALL"]])


func test_refuses_in_the_engines_order() -> void:
	await _start()
	var too_long := "a".repeat(501)
	await _look(client, ALLIANCE)
	await _expect_refusal_to_post(ALLIANCE, "", "INVALID_CHAT_TEXT")
	await _expect_refusal_to_post(ALLIANCE, too_long, "CHAT_TEXT_TOO_LONG")
	await _expect_refusal_to_post(ALLIANCE, "One", "NOT_IN_ALLIANCE")
	await client.alliance.found("The Hall", "HALL")
	await _look(client, ALLIANCE)
	await _expect_refusal_to_post(ALLIANCE, "\u200b", "INVALID_CHAT_TEXT")
	await _expect_refusal_to_post(ALLIANCE, "One", "CHAT_REQUIREMENTS_NOT_MET")

	assert_true((await client.chat.post(WORLD, "One")).ok)
	for text: String in ["", " \n", "\u3000\ufeff\u2028", "\u200b\u3164\u202e", "\u00ad\u0085"]:
		await _expect_refusal_to_post(WORLD, text, "INVALID_CHAT_TEXT")
	await _expect_refusal_to_post(WORLD, "😀".repeat(41), "CHAT_TEXT_TOO_LONG")
	await _expect_refusal_to_post(WORLD, "\u200b".repeat(41), "CHAT_TEXT_TOO_LONG")
	await _expect_refusal_to_post(WORLD, "Two", "CHAT_RATE_LIMITED")
	assert_eq(_texts(client, WORLD), ["One"])


func test_the_longest_text() -> void:
	await _start()
	for text: String in ["a".repeat(40), " " + "😀".repeat(40) + "\n"]:
		assert_eq(client.chat.missing_for_posting(WORLD, text), [])
		assert_true((await client.chat.post(WORLD, text)).ok)
		await pass_time(SECONDS_BETWEEN)
	assert_eq(_texts(client, WORLD), ["a".repeat(40), "😀".repeat(40)])


## Each player waits on their own, and in each chat on its own.
func test_waits_to_the_millisecond() -> void:
	await _start_together()
	assert_true((await client.chat.post(WORLD, "One")).ok)
	assert_true((await client.chat.post(ALLIANCE, "Here")).ok)
	assert_true((await ada.client.chat.post(WORLD, "Two")).ok)
	assert_eq(client.chat.time_to_post(ALLIANCE), 5.0)
	await pass_time(9.999)
	assert_almost_eq(client.chat.time_to_post(WORLD), 0.001, 0.0001)
	await _expect_refusal_to_post(WORLD, "Three", "CHAT_RATE_LIMITED")
	await pass_time(0.001)
	assert_eq(client.chat.missing_for_posting(WORLD, "Three"), [])
	assert_true((await client.chat.post(WORLD, "Three")).ok)
	assert_eq(_texts(client, WORLD), ["One", "Two", "Three"])


## The upgrade counts from the moment it is done, although nobody has saved the base since.
func test_an_alliance_asks_for_a_level() -> void:
	await _start_together(false)
	assert_true((await ada.client.daily_reward.claim()).ok)
	await _look(ada.client, ALLIANCE)
	var missing := ada.client.chat.missing_for_posting(ALLIANCE, "One")
	assert_eq(reasons(missing), ["CHAT_REQUIREMENTS_NOT_MET", "CHAT_REQUIREMENTS_NOT_MET"])
	assert_eq([missing[0].any_of[0].id, missing[1].needed], ["hall", 1])
	assert_eq(ada.client.chat.messages(ALLIANCE), [])


func test_a_player_in_no_alliance_has_no_such_chat() -> void:
	await _start_together()
	assert_true((await client.chat.post(ALLIANCE, "One")).ok)
	await _look(ada.client, ALLIANCE)
	assert_eq(_texts(ada.client, ALLIANCE), ["One"])
	assert_true((await ada.client.alliance.leave()).ok)
	assert_eq(_texts(ada.client, ALLIANCE), [])
	await _look(ada.client, ALLIANCE)
	assert_eq(
		reasons(ada.client.chat.missing_for_posting(ALLIANCE, "One")).slice(0, 1),
		["NOT_IN_ALLIANCE"]
	)

	# Another alliance, another chat.
	await pass_time(20)
	assert_true((await ada.client.alliance.found("The Den", "DEN")).ok)
	await _look(ada.client, ALLIANCE)
	assert_eq(_texts(ada.client, ALLIANCE), [])
	assert_eq(reasons(ada.client.chat.missing_for_posting(ALLIANCE, "One")).size(), 2)


## Somebody new sees what was written before them.
func test_a_new_member_reads_what_was_there() -> void:
	await _start(true)
	await client.alliance.found("The Hall", "HALL")
	assert_true((await client.chat.post(ALLIANCE, "One")).ok)
	await pass_time(1)
	await let_into_alliance(ada, client)
	await _look(ada.client, ALLIANCE)
	assert_eq(_texts(ada.client, ALLIANCE), ["One"])


func test_somebody_who_was_sent_away_reads_no_more() -> void:
	await _start_together()
	await client.chat.post(ALLIANCE, "One")
	await _look(ada.client, ALLIANCE)
	assert_eq(_texts(ada.client, ALLIANCE), ["One"])
	assert_true((await client.alliance.kick(_id_of(ada))).ok)
	await pass_time(SECONDS_UNTIL_OLD)
	await _look(ada.client, ALLIANCE)
	assert_eq(_texts(ada.client, ALLIANCE), [])


## Ada pages back, while the server forgets the oldest. She has slept when the last ones come, more
## than a page of them.
func test_reads_page_by_page_and_begins_anew_after_a_gap() -> void:
	await _start()
	for number: int in range(1, 71):
		assert_true((await client.chat.post(WORLD, str(number))).ok)
		await pass_time(SECONDS_BETWEEN)
	assert_eq(_texts(client, WORLD), _up(11, 70))
	assert_false(client.chat.has_older_messages(WORLD))

	await _look(ada.client, WORLD)
	assert_eq(_texts(ada.client, WORLD), _up(21, 70))
	assert_true(ada.client.chat.has_older_messages(WORLD))
	assert_true((await client.chat.post(WORLD, "71")).ok)
	assert_true((await ada.client.chat.older_messages(WORLD)).ok)
	assert_eq(_texts(ada.client, WORLD), _up(12, 70), "one more is gone, and one is new")
	assert_false(ada.client.chat.has_older_messages(WORLD))

	for number: int in range(72, 127):
		await pass_time(SECONDS_BETWEEN)
		await client.chat.post(WORLD, str(number))
	await _look(ada.client, WORLD)
	assert_eq(_texts(ada.client, WORLD), _up(67, 126), "more than a page of new ones")

	for number: int in range(127, 190):
		await pass_time(SECONDS_BETWEEN)
		await client.chat.post(WORLD, str(number))
	await _look(ada.client, WORLD)
	assert_eq(_texts(ada.client, WORLD), _up(140, 189), "the server has lost what came between")
	assert_true(ada.client.chat.has_older_messages(WORLD))
	assert_true((await ada.client.chat.older_messages(WORLD)).ok)
	assert_eq(_texts(ada.client, WORLD), _up(130, 189))
	assert_false(ada.client.chat.has_older_messages(WORLD))


func test_no_lost_answer_posts_twice() -> void:
	await _start()
	line.lost_answers = 2
	start(client.chat.post.bind(WORLD, "One"))
	await pass_time(10)
	assert_true(results[-1].ok, results[-1].reason)
	assert_eq(_texts(client, WORLD), ["One"])
	await _look(ada.client, WORLD)
	assert_eq(_texts(ada.client, WORLD), ["One"])


func test_a_busy_server_takes_it_later() -> void:
	await _start()
	set_busy(true)
	start(client.chat.post.bind(ALLIANCE, "One"))
	start(client.chat.post.bind(WORLD, "Two"))
	await pass_time(3)
	set_busy(false)
	await pass_time(5)
	assert_eq([results[0].reason, results[1].ok], ["NOT_IN_ALLIANCE", true])
	assert_eq(_texts(client, WORLD), ["Two"])


## The client has forgotten when the player wrote last, and finds it in what it reads.
func test_knows_the_wait_after_a_restart() -> void:
	await _start()
	await client.chat.post(WORLD, "One")
	restart()
	await client.sign_in()
	await pass_time(4)
	await _look(client, WORLD)
	assert_eq(client.chat.time_to_post(WORLD), 6.0)

	# This time nobody looks before.
	restart()
	await client.sign_in()
	assert_eq((await client.chat.post(WORLD, "Two")).reason, "CHAT_RATE_LIMITED")
	assert_eq(client.chat.time_to_post(WORLD), 6.0)


## Under the name that the engine gives a base, and not the one that the player chose.
func test_what_a_deleted_account_wrote_stays() -> void:
	await _start()
	await client.upgrade("signpost")
	assert_true((await client.quests.claim("introduce", 0)).ok)
	await client.upgrade("storehouse")
	await pass_time(10)
	client.profile.name()
	await pass_time(0)
	assert_true((await client.profile.set_avatar("second")).ok)
	assert_true((await client.profile.rename("Rex")).ok)
	await client.chat.post(WORLD, "One")
	assert_eq(client.chat.messages(WORLD)[0].author_name, "Rex")
	assert_true((await client.account.delete()).ok)
	await pass_time(1)
	clock.sleep(15 * SECONDS_PER_DAY)
	skip(15 * SECONDS_PER_DAY)
	await run_maintenance()
	ada.client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	await _look(ada.client, WORLD)
	var one := ada.client.chat.messages(WORLD)[0]
	assert_eq([one.text, one.author_avatar], ["One", "second"])
	assert_true(one.author_name.begins_with("Base-"))


## Both players are in, and `can_write` lets the first one have what an alliance asks for.
func _start(can_write: bool = false) -> void:
	await client.sign_in()
	if can_write:
		await _qualify()
	ada = join()
	await ada.client.sign_in()
	await pass_time(1)


func _start_together(can_write: bool = true) -> void:
	await _start(can_write)
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	await pass_time(1)
	await let_into_alliance(ada, client)
	ada.client.alliance.is_known()
	await pass_time(30)
	ada.client.alliance.is_known()
	await pass_time(0)
	assert_not_null(ada.client.alliance.mine())


## The second daily reward has the points for the VIP level.
func _qualify() -> void:
	assert_true((await client.daily_reward.claim()).ok)
	await sleep_days(1)
	assert_true((await client.daily_reward.claim()).ok)
	assert_true((await client.upgrade("hall")).ok)
	await pass_time(10)
	assert_eq([client.level_of("hall"), client.vip.level()], [2, 1])


func _look(player: FourXClient, kind: String) -> void:
	player.chat.messages(kind)
	await pass_time(0)


## The server refuses for the first thing that the client said was missing.
func _expect_refusal_to_post(kind: String, text: String, reason: String) -> void:
	var missing := client.chat.missing_for_posting(kind, text)
	var result := await client.chat.post(kind, text)
	assert_eq([result.reason, reasons(missing).slice(0, 1)], [reason, [reason]])


func _texts(player: FourXClient, kind: String) -> Array:
	return player.chat.messages(kind).map(
		func(message: FourXChatMessage) -> String: return message.text
	)


func _up(oldest: int, newest: int) -> Array:
	return range(oldest, newest + 1).map(func(number: int) -> String: return str(number))


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
