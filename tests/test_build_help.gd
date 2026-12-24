extends "support/client_test.gd"
## Helping each other to build, and what is read for it.

const ChangedPack := preload("support/changed_pack.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const HALL_SECONDS := 600
const HELP_SECONDS := 30
const SECONDS_UNTIL_LOOK := 30
const SECONDS_UNTIL_OLD := 10

const LIST := "/alliance/build-help"
const HELP := "/help"

var alliance: FourXAlliances
var results: Array[FourXResult]
var pack := "res://tests/content_with_help"
## A member of the player's alliance, with a phone of her own.
var ada: OtherPlayer
var hall: FourXBuild


func pack_folder() -> String:
	return pack


## The player leads an alliance with Ada in it, and builds a hall.
func before_each() -> void:
	super()
	results = []
	alliance = client.alliance
	await client.sign_in()
	assert_true((await alliance.found("The Hall")).ok)
	ada = add_player(server)
	await ada.client.sign_in()
	server.set_alliance(_id_of(ada), alliance.mine().id)
	_wake(client)
	_wake(ada.client)
	hall = await _build(client, "hall")
	line.sent.clear()
	news.clear()


func after_each() -> void:
	pack = "res://tests/content_with_help"


func test_reads_nothing_while_nobody_asks() -> void:
	_play(HALL_SECONDS + 60, func() -> void: alliance.mine())

	assert_eq(line.sent_to(LIST), [])
	assert_eq(finished(), ["hall 1"])


func test_reads_nothing_in_a_game_without_build_help() -> void:
	await _start_over(PACK_FOLDER)
	assert_true((await client.upgrade("barracks")).ok)
	restart()
	alliance = client.alliance
	await client.sign_in()
	_play(60, func() -> void: assert_eq(alliance.build_help(), []))

	assert_eq(line.sent_to(LIST), [])
	assert_eq([alliance.most_helps(), alliance.seconds_per_help()], [0, 0])
	assert_false(alliance.is_build_help_known())


func test_says_what_the_pack_says() -> void:
	assert_eq([alliance.most_helps(), alliance.seconds_per_help()], [2, HELP_SECONDS])


func test_shows_who_wants_help_with_what() -> void:
	server.set_profile(_own_id(), "second", "border")
	_wake(ada.client)
	await alliance.ask_for_help(hall)
	assert_eq(ada.client.alliance.build_help(), [])
	assert_false(ada.client.alliance.is_build_help_known())
	clock.advance(0)
	assert_true(ada.client.alliance.is_build_help_known())

	var request := ada.client.alliance.build_help()[0]
	assert_eq([request.base_id, request.is_own, request.is_helped], [_own_id(), false, false])
	assert_eq([request.building_id, request.slot, request.level], ["hall", 0, 1])
	assert_eq([request.avatar, request.frame], ["second", "border"])
	assert_string_contains(request.name, "Base-")
	assert_eq([request.ends_ms, request.help_count], [hall.ends_ms, 0])
	assert_eq(ada.client.alliance.time_to_help(request), float(HALL_SECONDS))
	clock.advance(5)
	assert_eq(ada.client.alliance.time_to_help(request), HALL_SECONDS - 5.0)


func test_is_read_every_ten_seconds_while_somebody_asks() -> void:
	_play(60, alliance.build_help)

	assert_between(line.sent_to(LIST).size(), 5, 6)


func test_the_own_request_is_there_with_the_result() -> void:
	assert_eq(alliance.missing_for_build_help(hall), [])
	assert_true((await alliance.ask_for_help(hall)).ok)

	var sent := line.sent_to(LIST)[0]
	assert_eq(sent.method, RequestScript.POST)
	assert_eq([sent.body], [{"buildingId": "hall", "slot": 0, "targetLevel": 1}])
	assert_eq(alliance.build_help().size(), 1)
	assert_true(alliance.build_help()[0].is_own)
	assert_eq(reasons(alliance.missing_for_build_help(hall)), ["BUILD_HELP_ALREADY_REQUESTED"])


## Two looks without news, and then one with a help.
func test_looks_every_half_a_minute_while_the_own_upgrade_waits() -> void:
	await alliance.ask_for_help(hall)
	line.sent.clear()
	clock.advance(SECONDS_UNTIL_LOOK - 0.5)
	assert_eq(line.sent, [])
	clock.advance(0.5)
	assert_eq(line.sent.size(), 1, "only the list")
	clock.advance(SECONDS_UNTIL_LOOK)
	assert_eq(line.sent_to(LIST).size(), 2)
	assert_eq(line.sent.size(), 2)

	await _help(ada)
	line.sent.clear()
	clock.advance(SECONDS_UNTIL_LOOK)
	assert_eq(_paths_sent(), [LIST, ""], "the list and then the base")
	assert_eq(client.time_left(hall), HALL_SECONDS - 90.0 - HELP_SECONDS)
	line.sent.clear()
	clock.advance(SECONDS_UNTIL_LOOK)
	assert_eq(_paths_sent(), [LIST], "the base knows it by now")


func test_every_other_read_of_the_list_counts_as_a_look() -> void:
	await alliance.ask_for_help(hall)
	clock.advance(20)
	alliance.build_help()
	clock.advance(0)
	line.sent.clear()
	clock.advance(SECONDS_UNTIL_LOOK - 0.5)
	assert_eq(line.sent, [])
	clock.advance(0.5)
	assert_eq(_paths_sent(), [LIST])


func test_looks_no_more_once_nobody_can_help() -> void:
	var bob := await _join()
	await alliance.ask_for_help(hall)
	await _help(ada)
	await _help(bob)
	clock.advance(SECONDS_UNTIL_LOOK)
	assert_eq(client.time_left(hall), HALL_SECONDS - SECONDS_UNTIL_LOOK - 2.0 * HELP_SECONDS)
	line.sent.clear()
	clock.advance(client.time_left(hall) - 1)

	assert_eq(line.sent, [])


func test_looks_no_more_after_the_end() -> void:
	await alliance.ask_for_help(hall)
	clock.advance(HALL_SECONDS)
	assert_eq(finished(), ["hall 1"])
	line.sent.clear()
	clock.advance(HALL_SECONDS)

	assert_eq(line.sent_to(LIST), [])


func test_a_second_upgrade_goes_on_waiting() -> void:
	var shed := await _build(client, "shed")
	await alliance.ask_for_help(shed)
	await alliance.ask_for_help(hall)
	clock.advance(50)
	assert_eq(finished(), ["shed 1"])
	await _help(ada)
	clock.advance(SECONDS_UNTIL_LOOK)

	assert_eq(client.time_left(hall), HALL_SECONDS - 80.0 - HELP_SECONDS)


## The client hears of a help only after the new end.
func test_an_upgrade_that_is_over_by_then_is_told_once() -> void:
	var shed := await _build(client, "shed")
	await alliance.ask_for_help(shed)
	clock.advance(1)
	await _help(ada)
	# It ends at 15 seconds, and the next look is at 30.
	clock.advance(28)
	assert_eq([finished(), client.level_of("shed")], [[], 0])
	clock.advance(1)
	assert_eq([finished(), client.level_of("shed")], [["shed 1"], 1])
	assert_eq(client.time_left(shed), 0.0)
	assert_eq(alliance.build_help(), [])
	clock.advance(HALL_SECONDS)
	assert_eq(finished(), ["shed 1", "hall 1"])


func test_a_help_that_came_while_the_phone_slept_is_told_once() -> void:
	await alliance.ask_for_help(hall)
	await _help(ada)
	let_phone_sleep(HALL_SECONDS - HELP_SECONDS)
	_wake(client)
	assert_eq(finished(), ["hall 1"])
	clock.advance(HALL_SECONDS)
	assert_eq(finished(), ["hall 1"])


func test_a_help_that_came_without_a_connection_shows_after_it() -> void:
	await alliance.ask_for_help(hall)
	line.is_cut = true
	await _help(ada)
	clock.advance(100)
	assert_eq(client.time_left(hall), HALL_SECONDS - 100.0)
	line.is_cut = false
	clock.advance(20)

	assert_eq(client.time_left(hall), HALL_SECONDS - 120.0 - HELP_SECONDS)


## Without a word from the game, which doesn't even ask for the alliance.
func test_knows_after_a_restart_that_it_asked() -> void:
	await alliance.ask_for_help(hall)
	restart()
	line.sent.clear()
	await client.sign_in()
	clock.advance(0)
	assert_eq(line.sent_to(LIST).size(), 1)
	await _help(ada)
	clock.advance(SECONDS_UNTIL_LOOK)

	assert_eq(client.time_left(client.builds()[0]), HALL_SECONDS - 30.0 - HELP_SECONDS)


## The same client goes on, after another phone had the player.
func test_knows_after_signing_in_again_that_it_asked() -> void:
	await alliance.ask_for_help(hall)
	# Ada signed in last.
	server._last_player = server._find_player(_own_id())
	server.end_session()
	_wake(client)
	assert_false(client.is_signed_in())
	assert_true((await client.sign_in()).ok)
	await _help(ada)
	clock.advance(SECONDS_UNTIL_LOOK)

	assert_eq(client.time_left(client.builds()[0]), HALL_SECONDS - 30.0 - HELP_SECONDS)


func test_looks_once_after_a_restart_when_it_did_not_ask() -> void:
	restart()
	line.sent.clear()
	await client.sign_in()
	clock.advance(HALL_SECONDS)

	assert_eq(line.sent_to(LIST).size(), 1)


func test_looks_once_after_a_restart_without_an_alliance() -> void:
	await alliance.leave()
	restart()
	line.sent.clear()
	await client.sign_in()
	clock.advance(HALL_SECONDS)

	assert_eq(line.sent_to(LIST).size(), 1)


func test_does_not_look_after_a_restart_when_nothing_is_built() -> void:
	clock.advance(HALL_SECONDS)
	restart()
	line.sent.clear()
	await client.sign_in()
	clock.advance(60)
	assert_eq(line.sent_to(LIST), [])
	# What starts from here on hasn't been asked for.
	await client.upgrade("shed")
	clock.advance(60)
	assert_eq(line.sent_to(LIST), [])


## Ada helps, and only then the player is sent away.
func test_a_help_from_before_the_player_was_sent_away_shows() -> void:
	await alliance.ask_for_help(hall)
	await _help(ada)
	clock.advance(SECONDS_UNTIL_LOOK - 1)
	_wake(client)
	server.set_alliance(_own_id(), "")
	await _build(client, "shed")
	line.sent.clear()
	clock.advance(1)
	assert_eq(client.time_left(hall), HALL_SECONDS - 30.0 - HELP_SECONDS)
	assert_eq(_paths_sent(), [LIST, ""])
	assert_eq(alliance.build_help(), [])
	clock.advance(0)
	assert_null(alliance.mine())

	line.sent.clear()
	clock.advance(400)
	assert_eq(line.sent_to(LIST), [])


## The alliance can be read before the list, such as for a screen that shows only that.
func test_a_help_shows_when_the_alliance_says_first_that_the_player_is_out() -> void:
	await alliance.ask_for_help(hall)
	clock.advance(SECONDS_UNTIL_OLD)
	_look(client)
	await _help(ada)
	server.set_alliance(_own_id(), "")
	line.sent.clear()
	clock.advance(SECONDS_UNTIL_LOOK - SECONDS_UNTIL_OLD)
	alliance.mine()
	clock.advance(0)

	assert_null(alliance.mine())
	assert_eq(_paths_sent(), ["/alliance", ""])
	assert_eq(client.time_left(hall), float(HALL_SECONDS - HELP_SECONDS - SECONDS_UNTIL_LOOK))


## Nobody has asked the client about the alliance since a leader let the player in.
func test_looks_when_the_player_asks_in_an_alliance_that_is_news() -> void:
	await alliance.leave()
	server.set_alliance(_own_id(), ada.client.alliance.mine().id)
	assert_true((await alliance.ask_for_help(hall)).ok)
	await _help(ada)
	clock.advance(SECONDS_UNTIL_LOOK)

	assert_eq(client.time_left(hall), float(HALL_SECONDS - HELP_SECONDS - SECONDS_UNTIL_LOOK))


## The answers can be lost, and the client learns of the alliance only later.
func test_looks_when_the_news_of_the_alliance_comes_after_the_order() -> void:
	await alliance.leave()
	server.set_alliance(_own_id(), ada.client.alliance.mine().id)
	line.lost_answers = 1000
	_start(alliance.ask_for_help.bind(hall))
	clock.advance(60)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.lost_answers = 0
	# The base that comes now is from before the help.
	clock.advance(20)
	await _help(ada)
	clock.advance(SECONDS_UNTIL_LOOK)

	assert_eq(client.time_left(hall), float(HALL_SECONDS - HELP_SECONDS - 80 - SECONDS_UNTIL_LOOK))


func test_the_player_can_go_as_soon_as_the_list_is_there() -> void:
	await alliance.ask_for_help(hall)
	var session := sessions.find_session("line")
	assert_eq(alliance.changed.connect(client.sign_out, CONNECT_ONE_SHOT), OK)
	clock.advance(SECONDS_UNTIL_LOOK + 1)
	assert_eq(client.builds(), [])
	line.sent.clear()
	sessions.update_session("line", session)
	assert_true((await client.sign_in()).ok)
	clock.advance(0)

	assert_eq(line.sent_to(LIST).size(), 1)


func test_what_is_missing_reads_the_list() -> void:
	await ada.client.alliance.ask_for_help(await _build(ada.client, "hall"))
	_look(client)
	var request := alliance.build_help()[0]
	for question: Callable in [
		alliance.missing_for_build_help.bind(hall), alliance.missing_for_helping.bind(request)
	]:
		clock.advance(SECONDS_UNTIL_OLD)
		line.sent.clear()
		question.call()
		clock.advance(0)
		assert_eq(line.sent_to(LIST).size(), 1)


func test_what_ends_first_comes_first_after_a_speed_up() -> void:
	await client.daily_reward.claim()
	await ada.client.alliance.ask_for_help(await _build(ada.client, "hut"))
	await alliance.ask_for_help(hall)
	assert_eq(_buildings_on_the_list(), ["hut", "hall"])
	assert_true((await client.use_item("speed-up", 9, client.builds()[0])).ok)

	assert_eq(_buildings_on_the_list(), ["hall", "hut"])


func test_the_same_end_keeps_the_order_of_the_server() -> void:
	for slot: int in 2:
		assert_true((await ada.client.upgrade("hut", slot)).ok)
	for build: FourXBuild in ada.client.builds():
		await ada.client.alliance.ask_for_help(build)
	_look(client)
	var requests := alliance.build_help()

	assert_eq(requests[0].ends_ms, requests[1].ends_ms)
	assert_eq([requests[0].slot, requests[1].slot], [0, 1])


func test_leaving_ends_the_looks() -> void:
	await alliance.ask_for_help(hall)
	await alliance.leave()
	assert_eq([alliance.build_help(), alliance.is_build_help_known()], [[], false])
	line.sent.clear()
	clock.advance(400)

	assert_eq(line.sent_to(LIST), [])


func test_a_request_is_gone_at_its_end_without_a_connection() -> void:
	await alliance.ask_for_help(hall)
	_look(ada.client)
	var request := ada.client.alliance.build_help()[0]
	ada.line.is_cut = true
	clock.advance(HALL_SECONDS - 0.5)
	assert_eq(ada.client.alliance.build_help().size(), 1)
	clock.advance(0.5)
	assert_eq(ada.client.alliance.build_help(), [])
	assert_eq(ada.client.alliance.time_to_help(request), 0.0)
	assert_eq(
		reasons(ada.client.alliance.missing_for_helping(request)), ["UNKNOWN_BUILD_HELP_REQUEST"]
	)


## The list doesn't know of the item yet, and the base does.
func test_the_own_end_follows_a_speed_up() -> void:
	await client.daily_reward.claim()
	await alliance.ask_for_help(hall)
	assert_true((await client.use_item("speed-up", 1, client.builds()[0])).ok)
	var request := alliance.build_help()[0]
	assert_eq(request.ends_ms, client.builds()[0].ends_ms)
	assert_eq(alliance.time_to_help(request), HALL_SECONDS - 60.0)
	assert_true((await client.use_item("speed-up", 9, client.builds()[0])).ok)

	assert_eq([finished(), alliance.build_help()], [["hall 1"], []])


func test_what_a_game_gets_is_its_own() -> void:
	await alliance.ask_for_help(hall)
	var list := alliance.build_help()
	list[0].help_count = 5
	list[0].is_helped = true
	list.clear()

	assert_eq([alliance.build_help()[0].help_count, alliance.build_help()[0].is_helped], [0, false])


func test_a_help_is_there_with_its_result() -> void:
	await alliance.ask_for_help(hall)
	_look(ada.client)
	ada.line.sent.clear()
	await _help(ada)

	var request := ada.client.alliance.build_help()[0]
	assert_eq([request.help_count, request.is_helped], [1, true])
	assert_eq(ada.client.alliance.time_to_help(request), float(HALL_SECONDS - HELP_SECONDS))
	assert_eq(ada.line.sent_to(HELP)[0].path.get_slice(LIST, 1), "/%s/help" % request.id)
	assert_eq([ada.line.sent_to(HELP)[0].body], [null])


## Bob has helped first, and Ada doesn't know.
func test_a_refusal_brings_a_new_list() -> void:
	var bob := await _join()
	var cleo := await _join()
	await alliance.ask_for_help(hall)
	_look(ada.client)
	await _help(bob)
	await _help(cleo)
	var request := ada.client.alliance.build_help()[0]
	assert_eq(ada.client.alliance.missing_for_helping(request), [])
	assert_eq((await ada.client.alliance.help(request)).reason, "BUILD_HELP_LIMIT_REACHED")

	assert_eq(ada.client.alliance.build_help()[0].help_count, 2)
	var missing := ada.client.alliance.missing_for_helping(request)[0]
	assert_eq(
		[missing.reason, missing.needed, missing.available], ["BUILD_HELP_LIMIT_REACHED", 2, 2]
	)


func test_a_lost_answer_helps_once() -> void:
	await alliance.ask_for_help(hall)
	_look(ada.client)
	ada.line.sent.clear()
	ada.line.lost_answers = 2
	_start(ada.client.alliance.help.bind(ada.client.alliance.build_help()[0]))
	clock.advance(5)

	var sent := ada.line.sent_to(HELP)
	assert_eq([sent.size(), sent[1].key, sent[2].key], [3, sent[0].key, sent[0].key])
	assert_true(results[0].ok, results[0].reason)
	assert_eq(ada.client.alliance.build_help()[0].help_count, 1)


## It has run all the same, and the client looks from then on.
func test_asking_without_an_answer_is_found_out() -> void:
	line.lost_answers = 100
	_start(alliance.ask_for_help.bind(hall))
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.lost_answers = 0
	clock.advance(20)
	await _help(ada)
	clock.advance(SECONDS_UNTIL_LOOK)

	assert_eq(client.time_left(hall), HALL_SECONDS - 81.0 - HELP_SECONDS)


## The end of the first order must not keep the list from being read after the second.
func test_two_orders_at_once() -> void:
	var shed := await _build(client, "shed")
	line.seconds_back = 0.2
	_start(alliance.ask_for_help.bind(hall))
	clock.advance(0.7)
	assert_eq(results, [])
	_start(alliance.ask_for_help.bind(shed))
	while results.size() < 2:
		clock.advance(0.05)

	assert_eq([results[0].ok, results[1].ok], [true, true])
	assert_eq(alliance.build_help().size(), 2)
	assert_false(alliance._help_watch.list().follows_orders)


func test_other_orders_do_not_read_the_list() -> void:
	await alliance.ask_for_help(hall)
	line.sent.clear()
	await alliance.set_description("Come in")
	await client.profile.set_avatar("default")

	assert_eq(line.sent_to(LIST), [])


## The list of the members is older than hers.
func test_the_name_of_somebody_new_comes_soon() -> void:
	var bob := await _join()
	await bob.client.alliance.ask_for_help(await _build(bob.client, "hall"))
	line.sent.clear()
	_look(client)
	assert_eq(alliance.build_help()[0].name, "")
	_look(client)
	assert_ne(alliance.build_help()[0].name, "")
	_play(5, alliance.build_help)
	assert_eq(line.sent_to("/alliance").size(), 1)

	var cleo := await _join()
	await cleo.client.alliance.ask_for_help(await _build(cleo.client, "hall"))
	clock.advance(SECONDS_UNTIL_OLD)
	# The list, then that she isn't known, and then the members.
	for step: int in 3:
		_look(client)
	assert_ne(alliance.build_help()[1].name, "")


## A server that fails to tell who is in the alliance isn't asked with every question.
func test_a_name_that_can_not_be_read_is_not_asked_for_all_the_time() -> void:
	var bob := await _join()
	await bob.client.alliance.ask_for_help(await _build(bob.client, "hall"))
	line.failing_path = "/alliance"
	line.sent.clear()
	_play(8, alliance.build_help)

	assert_eq(alliance.build_help()[0].name, "")
	assert_lt(line.sent_to("/alliance").size(), 8)


func test_lists_everything_that_is_missing_for_helping() -> void:
	await alliance.ask_for_help(hall)
	await _help(ada)
	await _help(await _join())
	clock.advance(SECONDS_UNTIL_OLD)
	_look(client)
	_look(ada.client)
	var request := alliance.build_help()[0]

	assert_eq(
		reasons(alliance.missing_for_helping(request)),
		["BUILD_HELP_SELF", "BUILD_HELP_LIMIT_REACHED"]
	)
	assert_eq(
		reasons(ada.client.alliance.missing_for_helping(request)),
		["BUILD_HELP_ALREADY_GIVEN", "BUILD_HELP_LIMIT_REACHED"]
	)


func test_needs_a_player_an_alliance_and_the_pack() -> void:
	await alliance.ask_for_help(hall)
	var request := alliance.build_help()[0]
	await alliance.leave()
	_expect_missing(request, "NOT_IN_ALLIANCE")

	client.sign_out()
	line.sent.clear()
	_expect_missing(request, FourXResult.NOT_SIGNED_IN)
	assert_eq((await alliance.ask_for_help(hall)).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq((await alliance.help(request)).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq([alliance.build_help(), alliance.time_to_help(request)], [[], 0.0])
	assert_eq(line.sent, [])

	await _start_over(PACK_FOLDER)
	_expect_missing(request, "ALLIANCE_BUILD_HELP_DISABLED")
	assert_eq((await alliance.ask_for_help(hall)).reason, "ALLIANCE_BUILD_HELP_DISABLED")
	assert_eq((await alliance.help(request)).reason, "ALLIANCE_BUILD_HELP_DISABLED")
	await alliance.leave()
	_expect_missing(request, "ALLIANCE_BUILD_HELP_DISABLED")
	assert_eq((await alliance.help(request)).reason, "ALLIANCE_BUILD_HELP_DISABLED")


func test_nothing_is_left_to_the_next_player() -> void:
	await alliance.ask_for_help(hall)
	client.sign_out()
	line.sent.clear()
	clock.advance(60)
	assert_eq(line.sent, [])
	await client.sign_in()
	server.set_alliance(_own_id(), ada.client.alliance.mine().id)
	alliance.mine()
	clock.advance(0)

	assert_not_null(alliance.mine())
	assert_eq([alliance.build_help(), alliance.is_build_help_known()], [[], false])


func test_passes_on_any_refusal() -> void:
	server.refuse_next_order("A_CODE_FROM_A_NEWER_ENGINE")
	# Ada signed in last.
	var result := await ada.client.alliance.ask_for_help(hall)

	assert_eq([result.ok, result.reason], [false, "A_CODE_FROM_A_NEWER_ENGINE"])


## The client doesn't take the request of another member, or of the level before, for this one.
func test_can_ask_for_what_another_member_asked_for() -> void:
	var hers := await _build(ada.client, "hall")
	assert_true((await ada.client.alliance.ask_for_help(hers)).ok)
	_look(client)
	line.is_cut = true

	assert_eq(alliance.build_help().size(), 1)
	assert_eq(alliance.missing_for_build_help(hall), [])


func test_can_ask_again_for_the_next_level() -> void:
	var hut := await _build(client, "hut")
	assert_true((await alliance.ask_for_help(hut)).ok)
	clock.advance(client.time_left(hut) + 1)
	var next := await _build(client, "hut")
	line.is_cut = true

	assert_eq(next.level, 2)
	assert_eq(alliance.missing_for_build_help(next), [])


func test_somebody_from_another_alliance_can_not_help() -> void:
	await alliance.ask_for_help(hall)
	var bob := add_player(server)
	await bob.client.sign_in()
	assert_true((await bob.client.alliance.found("Other")).ok)

	var result := await bob.client.alliance.help(alliance.build_help()[0])
	assert_eq(result.reason, "UNKNOWN_BUILD_HELP_REQUEST")


## What the player has by now counts, also when the server hasn't heard from them since.
func test_a_help_counts_what_was_finished_in_the_meantime() -> void:
	await _build(client, "workshop")
	await alliance.ask_for_help(hall)
	line.is_cut = true
	clock.advance(5)
	await _help(ada)
	line.is_cut = false
	clock.advance(60)

	assert_eq(client.time_left(hall), HALL_SECONDS - 65.0 - HELP_SECONDS - 10)


## The game has the old pack still.
func test_as_many_can_help_as_the_server_says() -> void:
	var newer := ChangedPack.new(pack_folder())
	newer.raise_all_numbers()
	server.update_pack(newer)
	assert_eq(alliance.most_helps(), 2)
	await alliance.ask_for_help(hall)
	assert_eq(alliance.most_helps(), 3)


## The new one lets three help, with 31 seconds each.
func test_goes_by_a_newer_pack() -> void:
	var newer := ChangedPack.new(pack_folder())
	newer.raise_all_numbers()
	server.update_pack(newer)
	client._pack.replace_with(Pack.new(newer))
	assert_eq([alliance.most_helps(), alliance.seconds_per_help()], [3, 31])
	await alliance.ask_for_help(hall)
	await _help(ada)
	clock.advance(SECONDS_UNTIL_LOOK)

	assert_eq(client.time_left(hall), HALL_SECONDS - 30.0 - 31.0)


func test_a_freed_client_leaves_nothing_behind() -> void:
	await alliance.ask_for_help(hall)
	var held := _hold_weakly()
	alliance = null
	client.free()
	line.sent.clear()
	clock.advance(60)

	assert_eq(line.sent, [])
	for each: WeakRef in held:
		assert_true(each.get_ref() == null)


## In a function of its own, because a local variable would hold them until the test ends.
func _hold_weakly() -> Array[WeakRef]:
	var watch := alliance._help_watch
	return [weakref(alliance), weakref(watch), weakref(alliance._build_help), weakref(watch.list())]


func _expect_missing(request: FourXHelpRequest, reason: String) -> void:
	assert_eq(reasons(alliance.missing_for_build_help(hall)), [reason])
	assert_eq(reasons(alliance.missing_for_helping(request)), [reason])


## A new server with another pack, and the player in it.
func _start_over(other_pack: String) -> void:
	client.free()
	pack = other_pack
	super.before_each()
	alliance = client.alliance
	await client.sign_in()
	await alliance.found("The Hall", "HALL")
	line.sent.clear()


## Another member. The player's client doesn't know of them yet.
func _join() -> OtherPlayer:
	var other := add_player(server)
	await other.client.sign_in()
	server.set_alliance(_id_of(other), ada.client.alliance.mine().id)
	_wake(other.client)
	return other


## Helps with what is first on the list.
func _help(player: OtherPlayer) -> void:
	_wake(player.client)
	_look(player.client)
	var result := await player.client.alliance.help(player.client.alliance.build_help()[0])
	assert_true(result.ok, result.reason)


func _build(player: FourXClient, building_id: String) -> FourXBuild:
	assert_true((await player.upgrade(building_id)).ok)
	return player.builds()[-1]


## Reads the alliance again, whatever the client knows.
func _wake(player: FourXClient) -> void:
	player.notification(NOTIFICATION_APPLICATION_RESUMED)
	player.alliance.is_known()
	clock.advance(0)


func _look(player: FourXClient) -> void:
	player.alliance.build_help()
	clock.advance(0)


func _buildings_on_the_list() -> Array:
	return alliance.build_help().map(
		func(request: FourXHelpRequest) -> String: return request.building_id
	)


## Asks four times a second, like a screen.
func _play(seconds: float, question: Callable) -> void:
	for step: int in int(seconds * 4):
		question.call()
		clock.advance(0.25)


## Behind the address of the base.
func _paths_sent() -> Array:
	return line.sent.map(
		func(request: RequestScript) -> String:
			return request.path.trim_prefix("/bases/%s" % _own_id())
	)


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
