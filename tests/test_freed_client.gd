extends "support/client_test.gd"
## A client that is freed while something waits: nothing of it goes on. GUT also fails a test in
## which something is logged.

## Long enough for everything that waits to give up, and for every alarm.
const LONG := 600.0

var pack := PACK_FOLDER
## What orders gave to those who wait for them. A freed client gives nothing.
var results: Array[Variant]


func before_each() -> void:
	super()
	results = []
	await client.sign_in()
	line.sent.clear()
	news.clear()
	server.answer_delay_seconds = 1


func after_each() -> void:
	pack = PACK_FOLDER


func pack_folder() -> String:
	return pack


func test_an_order_of_the_base_waits_for_its_answer() -> void:
	_start(func() -> FourXResult: return await client.upgrade("barracks"))
	_expect_silence_after(0.5, ["builds"])


func test_an_order_of_the_base_waits_for_a_server_that_is_gone() -> void:
	line.is_cut = true
	_start(func() -> FourXResult: return await client.upgrade("barracks"))
	clock.advance(5)
	_expect_silence()


func test_the_base_is_read_after_an_order_was_refused() -> void:
	_start(func() -> FourXResult: return await client.upgrade("castle in the air"))
	clock.advance(1.5)
	assert_eq(results.size(), 1)
	results.clear()
	assert_true(line.is_waiting())
	_expect_silence()


func test_an_order_of_a_part_waits_for_its_answer() -> void:
	_start(func() -> FourXResult: return await client.profile.rename("Rex"))
	_expect_silence_after(0.5, ["profile"])


func test_an_order_of_a_part_waits_for_the_reads_after_it() -> void:
	_start(func() -> FourXResult: return await client.profile.rename("Rex"))
	_expect_silence_after(1.5, ["profile", "unlocks"])


func test_a_claim_waits_for_its_answer() -> void:
	_start(func() -> FourXClaim: return await client.daily_reward.claim())
	_expect_silence_after(0.5, ["sign-in"])


func test_a_claim_waits_for_the_reads_after_it() -> void:
	_start(func() -> FourXClaim: return await client.daily_reward.claim())
	_expect_silence_after(1.5, ["sign-in", "sign-in"])


## The claim is decided, and then nothing comes back any more.
func test_a_claim_waits_for_reads_that_get_no_answer() -> void:
	_start(func() -> FourXClaim: return await client.daily_reward.claim())
	clock.advance(1)
	line.is_cut = true
	clock.advance(5)
	assert_gt(line.sent_to("sign-in").size(), 1)
	_expect_silence()


func test_an_opening_waits_for_its_answer() -> void:
	await _play_with_drops()
	_start(func() -> FourXOpening: return await client.use_item("red-ticket"))
	_expect_silence_after(0.5, ["use"])


func test_an_opening_waits_for_the_counts_after_it() -> void:
	await _play_with_drops()
	_start(func() -> FourXOpening: return await client.use_item("red-ticket"))
	_expect_silence_after(1.5, ["use", "drops"])


## The second call waits for the first one's.
func test_older_announcements_wait_for_their_answer() -> void:
	await _lead_an_alliance()
	_start(func() -> FourXResult: return await client.alliance.older_announcements())
	_start(func() -> FourXResult: return await client.alliance.older_announcements())
	_expect_silence_after(0.5, ["announcements"])


func test_an_announcement_waits_for_the_reads_after_it() -> void:
	await _lead_an_alliance()
	_start(func() -> FourXResult: return await client.alliance.announce("One"))
	_expect_silence_after(1.5, ["announcements", "alliance"])


func test_a_chat_message_waits_for_its_answer() -> void:
	_start(func() -> FourXResult: return await client.chat.post(FourXChat.WORLD, "One"))
	_expect_silence_after(0.5, ["messages"])


## Nobody has looked at the chat, so its newest messages are read with the own one.
func test_a_chat_message_waits_for_the_read_after_it() -> void:
	_start(func() -> FourXResult: return await client.chat.post(FourXChat.WORLD, "One"))
	_expect_silence_after(1.5, ["messages", "messages"])


## The second call waits for the first one's.
func test_older_chat_messages_wait_for_their_answer() -> void:
	_start(func() -> FourXResult: return await client.chat.older_messages(FourXChat.WORLD))
	_start(func() -> FourXResult: return await client.chat.older_messages(FourXChat.WORLD))
	_expect_silence_after(0.5, ["messages"])


func test_a_sign_in_waits_for_its_answer() -> void:
	client.sign_out()
	_start(func() -> FourXResult: return await client.sign_in())
	_expect_silence_after(0.5, ["sign-in"])


## The base goes on after it has told something, and would read itself again.
func test_a_game_leaves_when_it_hears_of_a_job_that_ended() -> void:
	server.answer_delay_seconds = 0
	assert_true((await client.upgrade("barracks")).ok)
	var formations := client.formations
	formations.changed.connect(_leave)
	clock.advance(LONG)

	assert_false(is_instance_valid(client))
	assert_eq(line.sent, [])
	assert_false(formations.is_known())


## Starts over with a pack in which items give something by chance. Only for somebody who has asked
## for the counts, an opening waits for them.
func _play_with_drops() -> void:
	pack = "res://tests/content_with_drops"
	await before_each()
	server.set_items("red-ticket", 5)
	server.answer_delay_seconds = 0
	client.drops.chances_of("red-ticket")
	clock.advance(0)
	client.drops.guaranteed_in("red-ticket")
	clock.advance(0)
	server.answer_delay_seconds = 1
	line.sent.clear()


func _lead_an_alliance() -> void:
	server.answer_delay_seconds = 0
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	server.answer_delay_seconds = 1
	line.sent.clear()
	news.clear()


## Both end at the same moment. The client says first that the quests may be old, and a read of them
## that waited is sent again. The game hears of its answer before the client looks at the perk.
func test_a_game_leaves_when_a_job_and_a_perk_end() -> void:
	server.answer_delay_seconds = 0
	server.add_build("barracks", 10)
	server.add_perk("builder", 10)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(9.5)
	line.is_cut = true
	client.quests.all()
	clock.advance(0)
	line.is_cut = false
	client.quests.changed.connect(_leave)
	assert_eq([client.builds().size(), client.perks().size()], [1, 1])
	clock.advance(0.5)

	assert_false(is_instance_valid(client))
	clock.advance(LONG)
	assert_eq(line.sent, [])


func test_a_game_leaves_with_the_first_of_two_results() -> void:
	line.is_cut = true
	_start(func() -> FourXClaim: return await client.daily_reward.claim())
	_start(
		func() -> FourXResult:
			var result := await client.profile.rename("Rex")
			_leave()
			return result
	)
	_start(func() -> FourXResult: return await client.profile.set_avatar("second"))
	clock.advance(LONG)

	assert_false(is_instance_valid(client))
	assert_eq(results.size(), 2)
	assert_eq(line.sent, [])


## The base is read every half minute then.
func test_a_march_gathers() -> void:
	server.answer_delay_seconds = 0
	server.set_units("guard", 20)
	assert_true((await client.marches.send_to_node("quarry", {"guard": 20})).ok)
	clock.advance(10)
	assert_eq(client.marches.all()[0].phase, FourXMarch.GATHERING)
	_expect_silence()


func _leave() -> void:
	if is_instance_valid(client):
		client.free()
		line.sent.clear()


## `paths` is how those end that were sent by then, so that a test frees the client at the moment it
## means.
func _expect_silence_after(seconds: float, paths: Array[String]) -> void:
	clock.advance(seconds)
	var sent := line.sent.map(
		func(request: FourXConnection.Request) -> String: return request.path.get_file()
	)
	assert_eq(sent, paths)
	_expect_silence()


func _expect_silence() -> void:
	assert_eq(results, [], "it still waits")
	client.free()
	line.sent.clear()
	news.clear()
	var alarms_before := clock.alarms_set
	clock.advance(LONG)
	line.is_cut = false
	clock.advance(LONG)

	assert_eq(line.sent, [])
	assert_eq(clock.alarms_set, alarms_before)
	assert_eq(news, [])
	assert_eq(results, [])


## Doesn't wait, so that the test can go on. `order` waits like a game does.
func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
