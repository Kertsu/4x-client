extends "support/client_test.gd"
## What is written to everybody in the player's alliance, and what is read for it.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const PAGE_SIZE := 20
const SECONDS_UNTIL_OLD := 10
const SECONDS_BETWEEN := 60

const FIRST_PAGE := "/alliance/announcements"

var alliance: FourXAlliances
var results: Array[FourXResult]
## Ada and Bob, by the ids of their bases.
var ada: String
var bob: String
var hall: String


## With room for many players, and for three in an alliance.
func pack_folder() -> String:
	return "res://tests/content_with_ranks"


func before_each() -> void:
	super()
	results = []
	alliance = client.alliance
	await client.sign_in()
	ada = server.add_player("Ada")
	bob = server.add_player("Bob")
	line.sent.clear()


func test_reads_nothing_for_a_game_that_never_asks() -> void:
	await _lead_ada()
	_play(120, func() -> void: alliance.mine())

	assert_eq(_pages_read(), 0)


func test_reads_nothing_for_a_player_in_no_alliance() -> void:
	_play(120, _ask_everything)

	assert_eq(_pages_read(), 0)
	assert_eq([alliance.announcements(), alliance.are_announcements_known()], [[], false])


func test_shows_who_wrote_what_and_when() -> void:
	await _lead_ada()
	server.add_announcement(ada, "  Hello\nall ")
	assert_eq(alliance.announcements(), [])
	assert_eq(_pages_read(), 0, "a question sends nothing right away")
	clock.advance(0)

	var hello := alliance.announcements()[0]
	assert_eq([hello.text, hello.author_id, hello.is_own], ["Hello\nall", ada, false])
	assert_eq([hello.author_name, hello.author_avatar, hello.author_frame], ["Ada", "default", ""])
	assert_eq(hello.posted_ms, server._now_ms())
	assert_ne(hello.id, "")
	assert_true(alliance.are_announcements_known())
	assert_eq(line.sent_to("/profile"), [], "the members are known")


func test_the_own_one_is_there_with_the_result() -> void:
	await _lead_ada()
	# Nobody has asked for them before.
	var result := await alliance.announce(" Rally at eight ")
	assert_true(result.ok, result.reason)
	line.sent.clear()

	var rally := alliance.announcements()[0]
	assert_eq([rally.text, rally.is_own, rally.author_id], ["Rally at eight", true, _own_id()])
	clock.advance(0)
	assert_eq(line.sent, [])


func test_other_orders_do_not_read_them() -> void:
	await _lead_ada()
	_look()
	line.sent.clear()
	assert_true((await alliance.set_description("Come in")).ok)
	assert_true((await client.profile.set_avatar("default")).ok)
	assert_true((await alliance.leave()).ok)

	assert_eq(_pages_read(), 0)


func test_what_a_game_gets_is_its_own() -> void:
	await _lead_ada()
	await alliance.announce("One")
	var list := alliance.announcements()
	list[0].text = "Two"
	list.clear()

	assert_eq(_texts(), ["One"])


func test_new_ones_show_while_somebody_looks() -> void:
	await _lead_ada()
	_look()
	server.add_announcement(ada, "One")
	var told: Array[Array] = []
	alliance.changed.connect(func() -> void: told.append(_texts()))
	_play(SECONDS_UNTIL_OLD + 0.5, alliance.announcements)

	assert_eq(told, [["One"]])


func test_reads_every_ten_seconds_and_not_after_the_last_question() -> void:
	await _lead_ada()
	_play(60, alliance.announcements)
	assert_between(_pages_read(), 5, 6)
	line.sent.clear()
	clock.advance(1000)

	assert_eq(line.sent, [])


## Whoever writes, the next one can't come before a minute is over.
func test_does_not_look_for_new_ones_before_there_can_be_one() -> void:
	await _lead_ada()
	server.add_announcement(ada, "One")
	_look()
	line.sent.clear()
	_play(SECONDS_BETWEEN - 1, _ask_everything)
	assert_eq(_pages_read(), 0)
	clock.advance(1)
	server.add_announcement(ada, "Two")
	_look()

	assert_eq(_texts(), ["Two", "One"])


func test_hears_at_once_of_one_from_the_fake_server() -> void:
	await _lead_ada()
	_look()
	line.has_doorbell = true
	server.add_announcement(ada, "One")
	_look()

	assert_eq(_texts(), ["One"])


func test_older_ones_come_when_a_game_wants_them() -> void:
	await _lead_ada()
	_write(45)
	assert_false(alliance.has_older_announcements())
	_look()
	assert_eq(_texts(), _down(45, 26))
	assert_true(alliance.has_older_announcements())

	line.sent.clear()
	var told: Array[int] = []
	alliance.changed.connect(func() -> void: told.append(_texts().size()))
	assert_true((await alliance.older_announcements()).ok)
	assert_eq(_texts(), _down(45, 6))
	assert_eq(told, [40])
	assert_eq(line.sent.size(), 1)
	assert_string_contains(line.sent[0].path, "?after=20")
	assert_false(":" in line.sent[0].path, "the moment is encoded")
	assert_true((await alliance.older_announcements()).ok)
	assert_eq(_texts(), _down(45, 1))
	assert_false(alliance.has_older_announcements())

	line.sent.clear()
	assert_true((await alliance.older_announcements()).ok)
	assert_eq(line.sent, [], "there are no more")


func test_new_ones_come_on_top_of_older_ones() -> void:
	await _lead_ada()
	_write(48)
	_look()
	await alliance.older_announcements()
	await alliance.older_announcements()
	assert_eq(_texts(), _down(48, 1))
	_write(5, 49)
	_look()

	assert_eq(_texts(), _down(53, 4), "the server keeps 50")
	assert_false(alliance.has_older_announcements())


func test_begins_anew_when_too_many_came_meanwhile() -> void:
	await _lead_ada()
	_write(30)
	_look()
	await alliance.older_announcements()
	_write(25, 31)
	_look()
	assert_eq(_texts(), _down(55, 36))
	assert_true(alliance.has_older_announcements())
	await alliance.older_announcements()

	assert_eq(_texts(), _down(55, 16))


## The list has begun anew while the older page waited, so that page would leave a gap.
func test_older_ones_fit_even_when_the_list_begins_anew_meanwhile() -> void:
	await _lead_ada()
	_write(30)
	_look()
	_write(25, 31)
	alliance.mine()
	clock.advance(0)
	line.seconds_back = 1
	alliance.announcements()
	clock.advance(0.5)
	assert_eq(_texts(), _down(30, 11))
	_start(alliance.older_announcements)
	clock.advance(5)

	assert_true(results[0].ok)
	assert_eq(_texts(), _down(55, 16))


func test_older_ones_before_any_are_the_first() -> void:
	await _lead_ada()
	_write(30)
	assert_true((await alliance.older_announcements()).ok)

	assert_eq(_texts(), _down(30, 11))


func test_two_calls_for_older_ones_wait_for_the_same() -> void:
	await _lead_ada()
	_write(50)
	_look()
	line.sent.clear()
	line.seconds_back = 1
	_start(alliance.older_announcements)
	_start(alliance.older_announcements)
	assert_eq(results, [])
	clock.advance(1)

	assert_eq([results.size(), results[0].ok, results[1].ok], [2, true, true])
	assert_eq(_texts(), _down(50, 11))
	assert_eq(line.sent.size(), 1)
	_start(alliance.older_announcements)
	clock.advance(1)
	assert_eq(_texts(), _down(50, 1))


func test_older_ones_can_be_asked_for_again_after_a_lost_connection() -> void:
	await _lead_ada()
	_write(30)
	_look()
	line.is_cut = true
	_start(alliance.older_announcements)
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(_texts(), _down(30, 11))
	assert_true(alliance.has_older_announcements())

	line.is_cut = false
	clock.advance(20)
	assert_true((await alliance.older_announcements()).ok)
	assert_eq(_texts(), _down(30, 1))


func test_a_lost_answer_brings_older_ones_once() -> void:
	await _lead_ada()
	_write(30)
	_look()
	line.lost_answers = 1
	_start(alliance.older_announcements)
	clock.advance(5)

	assert_true(results[0].ok)
	assert_eq(_texts(), _down(30, 1))


func test_older_ones_of_another_alliance_are_not_mixed_in() -> void:
	await _join_ada()
	_write(30)
	_look()
	var other := server.add_alliance(bob, "Other", "OTH")
	server.add_announcement(bob, "Theirs")
	line.seconds_back = 1
	_start(alliance.older_announcements)
	# The server has read them by now. The client is told of the alliance after that.
	server.set_alliance(_own_id(), other)
	clock.advance(1)
	assert_true(results[0].ok)
	line.seconds_back = 0
	clock.advance(SECONDS_BETWEEN)
	_play(1, _ask_everything)

	assert_eq(_texts(), ["Theirs"])


## The server answers about the alliance that the player is in by then.
func test_older_ones_from_another_alliance_are_refused() -> void:
	var other := server.add_alliance(bob, "Other", "OTH")
	server.add_announcement(bob, "Theirs")
	await _join_ada()
	_write(30)
	_look()
	server.set_alliance(_own_id(), other)

	assert_eq((await alliance.older_announcements()).reason, "NOT_IN_ALLIANCE")
	assert_eq(alliance.announcements(), [])
	_play(1, _ask_everything)
	assert_eq([alliance.mine().name, _texts()], ["Other", ["Theirs"]])


## The read for the alliance from before is still under way, and has nothing to say here.
func test_older_ones_of_the_next_alliance_do_not_wait_for_the_last() -> void:
	var other := server.add_alliance(bob, "Other", "OTH")
	for number: int in 30:
		server.add_announcement(bob, str(number + 1))
		clock.advance(SECONDS_BETWEEN)
	await _join_ada()
	_write(30)
	_look()
	server.set_alliance(_own_id(), other)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	alliance.mine()
	line.seconds_back = 1
	clock.advance(0.5)
	_start(alliance.older_announcements)
	# The alliance is known, and the older ones of the last one were asked for just before.
	clock.advance(0.7)
	assert_eq([alliance.mine().name, results], ["Other", []])
	_start(alliance.older_announcements)
	while results.is_empty():
		clock.advance(0.1)
	assert_eq([results.size(), results[0].reason], [1, "NOT_IN_ALLIANCE"])
	# This one waits for the second, which goes on.
	_start(alliance.older_announcements)
	line.sent.clear()
	clock.advance(5)

	assert_eq([results.size(), results[1].ok, results[2].ok], [3, true, true])
	assert_eq(_pages_read(), 0, "it is on its way already")
	assert_eq(_texts(), _down(30, 11))


func test_the_first_ones_from_another_alliance_are_refused() -> void:
	var other := server.add_alliance(bob, "Other", "OTH")
	server.add_announcement(bob, "Theirs")
	await _join_ada()
	server.set_alliance(_own_id(), other)

	assert_eq((await alliance.older_announcements()).reason, "NOT_IN_ALLIANCE")
	assert_eq(alliance.announcements(), [])
	_play(1, _ask_everything)
	assert_eq([alliance.mine().name, _texts()], ["Other", ["Theirs"]])


func test_leaving_while_older_ones_are_on_their_way() -> void:
	await _join_ada()
	_write(30)
	_look()
	line.seconds_back = 1
	_start(alliance.older_announcements)
	_start(alliance.leave)
	clock.advance(10)

	assert_eq(results.size(), 2)
	assert_eq([alliance.mine(), alliance.announcements()], [null, []])
	assert_false(alliance.has_older_announcements())
	line.sent.clear()
	_start(alliance.older_announcements)
	assert_eq([results.size(), line.sent.size()], [3, 0])
	assert_eq(results[-1].reason, "NOT_IN_ALLIANCE")


func test_signing_out_while_older_ones_are_on_their_way() -> void:
	await _lead_ada()
	_write(30)
	_look()
	line.seconds_back = 1
	_start(alliance.older_announcements)
	_start(alliance.older_announcements)
	client.sign_out()
	assert_eq(
		results.map(func(result: FourXResult) -> String: return result.reason),
		[FourXResult.NO_ANSWER, FourXResult.NO_ANSWER]
	)
	clock.advance(5)
	assert_eq(alliance.announcements(), [])
	assert_eq((await alliance.older_announcements()).reason, FourXResult.NOT_SIGNED_IN)

	line.seconds_back = 0
	await client.sign_in()
	assert_true((await alliance.found("Two", "TWO")).ok)
	_look()
	assert_eq([_texts(), alliance.are_announcements_known()], [[], true])


## The list is refused before the alliance itself is old.
func test_somebody_who_was_sent_away_sees_no_more() -> void:
	await _join_ada()
	server.add_announcement(ada, "One")
	_look()
	clock.advance(SECONDS_BETWEEN)
	_look()
	assert_eq(_texts(), ["One"])
	clock.advance(SECONDS_UNTIL_OLD)
	server.set_alliance(_own_id(), "")
	alliance.announcements()
	clock.advance(0)
	assert_eq(_texts(), [])
	clock.advance(0)
	assert_null(alliance.mine())
	line.sent.clear()
	_play(20, alliance.announcements)

	assert_eq(_pages_read(), 0)


## For a game that draws only when something has changed.
func test_tells_somebody_who_was_sent_away() -> void:
	await _join_ada()
	server.add_announcement(ada, "One")
	_look()
	clock.advance(SECONDS_BETWEEN)
	alliance.mine()
	clock.advance(0)
	server.set_alliance(_own_id(), "")
	var told: Array[Array] = []
	alliance.changed.connect(func() -> void: told.append([_texts(), alliance.mine() == null]))
	alliance.announcements()
	clock.advance(1)

	assert_eq(told, [[[], false], [[], true]])


func test_somebody_who_was_sent_away_gets_no_older_ones() -> void:
	await _join_ada()
	_write(30)
	_look()
	server.set_alliance(_own_id(), "")

	var result := await alliance.older_announcements()
	assert_eq([result.reason, result.message], ["NOT_IN_ALLIANCE", "refused for the alliance"])
	assert_eq(_texts(), [])
	clock.advance(0)
	assert_null(alliance.mine())


func test_an_order_of_somebody_who_was_sent_away_shows_it() -> void:
	await _join_ada()
	server.set_alliance_rank(_own_id(), "officer")
	server.set_alliance(_own_id(), "")

	assert_eq((await alliance.announce("One")).reason, "NOT_IN_ALLIANCE")
	assert_null(alliance.mine())
	assert_eq(_texts(), [])


## Leaving doesn't take anything back, and the next leader has the same list.
func test_an_author_who_has_left_keeps_their_name() -> void:
	await _lead_ada()
	_write(3)
	server.set_alliance(ada, "")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	alliance.announcements()
	clock.advance(0)
	assert_eq(alliance.announcements()[0].author_name, "", "it is read now")
	_play(1, alliance.announcements)

	assert_eq(_authors(), ["Ada", "Ada", "Ada"])
	assert_eq(line.sent_to("%s/profile" % ada).size(), 1, "once for all of them")
	_play(120, alliance.announcements)
	assert_eq(line.sent_to("%s/profile" % ada).size(), 1)


func test_shows_the_looks_of_every_author() -> void:
	await _lead_ada()
	server.set_profile(ada, "second", "border")
	server.add_announcement(ada, "One")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	var one := alliance.announcements()[0]
	assert_eq([one.author_avatar, one.author_frame], ["second", "border"], "a member")

	server.set_alliance(ada, "")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_play(1, alliance.announcements)
	one = alliance.announcements()[0]
	assert_eq([one.author_name, one.author_avatar, one.author_frame], ["Ada", "second", "border"])


## Somebody else puts the next player into the same alliance before the client has read anything.
func test_nothing_is_left_to_the_next_player() -> void:
	await _lead_ada()
	server.add_announcement(ada, "One")
	_look()
	client.sign_out()
	await client.sign_in()
	# There is only one seat for a novice.
	server.set_alliance_rank(ada, "elder")
	server.set_alliance(_own_id(), hall)
	alliance.mine()
	clock.advance(0)
	assert_eq([alliance.mine().id, _texts()], [hall, []])
	clock.advance(0)

	assert_eq(_texts(), ["One"])


func test_leaving_ends_all_that_is_read() -> void:
	await _lead_ada()
	server.add_announcement(ada, "One")
	server.set_alliance(ada, "")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_play(1, alliance.announcements)
	assert_eq(alliance._keeper._answers.size(), 3)
	await alliance.leave()

	assert_eq(alliance._keeper._answers.size(), 1, "only the membership is left")


func test_tells_of_the_name_of_an_author_who_has_left() -> void:
	await _lead_ada()
	server.add_announcement(ada, "One")
	server.set_alliance(ada, "")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	var told: Array[Array] = []
	alliance.changed.connect(func() -> void: told.append(_authors()))
	alliance.announcements()
	clock.advance(1)

	assert_eq(told[-1], ["Ada"])


func test_forgets_an_author_whose_last_one_is_gone() -> void:
	await _lead_ada()
	server.add_announcement(ada, "One")
	server.set_alliance(ada, "")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_play(1, alliance.announcements)
	assert_eq(alliance._announcements._profiles.base_ids(), [ada])
	server.set_alliance(bob, alliance.mine().id)
	for number: int in 25:
		clock.advance(SECONDS_BETWEEN)
		server.add_announcement(bob, str(number))
	_look()

	assert_eq(alliance._announcements._profiles.base_ids(), [])


func test_says_when_the_alliance_can_write_again() -> void:
	await _lead_ada()
	assert_eq(alliance.missing_for_announcing("One"), [])
	assert_true((await alliance.announce("One")).ok)
	var missing := alliance.missing_for_announcing("Two")[0]
	assert_eq([missing.reason, missing.needed], ["ANNOUNCEMENT_RATE_LIMITED", 60])
	clock.advance(59)
	assert_eq(alliance.missing_for_announcing("Two")[0].needed, 1)
	clock.advance(1)
	assert_eq(alliance.missing_for_announcing("Two"), [])
	assert_true((await alliance.announce("Two")).ok)


## A screen that only has a text field doesn't have to show the others.
func test_asking_what_is_missing_reads_them() -> void:
	await _lead_ada()
	server.add_announcement(ada, "One")
	alliance.missing_for_announcing("Two")
	clock.advance(0)

	assert_eq(reasons(alliance.missing_for_announcing("Two")), ["ANNOUNCEMENT_RATE_LIMITED"])


## Its refusal has the status of too many requests, which are sent again.
func test_a_refusal_for_the_wait_is_final() -> void:
	await _lead_ada()
	_look()
	server.add_announcement(ada, "One")
	line.sent.clear()
	assert_eq((await alliance.announce("Two")).reason, "ANNOUNCEMENT_RATE_LIMITED")
	assert_eq(_orders_sent().size(), 1)
	assert_eq(_texts(), ["One"], "now the client knows why")
	assert_eq(alliance.missing_for_announcing("Two")[0].needed, 60)
	clock.advance(120)
	assert_eq(_orders_sent().size(), 1)


func test_a_lost_answer_writes_once() -> void:
	await _lead_ada()
	line.lost_answers = 2
	_start(alliance.announce.bind("One"))
	clock.advance(5)

	var sent := _orders_sent()
	assert_eq([sent.size(), sent[1].key, sent[2].key], [3, sent[0].key, sent[0].key])
	assert_eq([sent[0].body], [{"text": "One"}])
	assert_true(results[0].ok, results[0].reason)
	assert_eq(_texts(), ["One"])


## The first is refused, and the client still reads what changed when the second leaves.
func test_the_second_of_two_orders_is_there_with_its_result() -> void:
	await _lead_ada()
	server.add_announcement(ada, "Theirs")
	_look()
	clock.advance(59.9)
	line.seconds_back = 0.2
	_start(alliance.announce.bind("Mine"))
	clock.advance(0.7)
	assert_eq(results, [], "it still reads")
	_start(alliance.announce.bind("Mine"))
	while results.size() < 2:
		clock.advance(0.05)

	assert_eq([results[0].reason, results[1].ok], ["ANNOUNCEMENT_RATE_LIMITED", true])
	assert_eq(_texts(), ["Mine", "Theirs"])
	assert_eq(alliance.missing_for_announcing("x").size(), 1)
	assert_false(alliance._announcements._newest.follows_orders)


## It has run all the same, and shows once the connection is back.
func test_an_order_without_an_answer_shows_later() -> void:
	await _lead_ada()
	line.lost_answers = 100
	_start(alliance.announce.bind("One"))
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.lost_answers = 0
	_play(20, alliance.announcements)

	assert_eq(_texts(), ["One"])


func test_only_some_may_write() -> void:
	await _join_ada()
	assert_eq(reasons(alliance.missing_for_announcing("One")), ["NOT_PERMITTED"])
	assert_eq((await alliance.announce("One")).reason, "NOT_PERMITTED")
	# An elder can send others away, and that is something else.
	server.set_alliance_rank(_own_id(), "elder")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	assert_eq(reasons(alliance.missing_for_announcing("One")), ["NOT_PERMITTED"])
	server.set_alliance_rank(_own_id(), "officer")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()

	assert_eq(alliance.missing_for_announcing("One"), [])
	assert_true((await alliance.announce("One")).ok)


func test_needs_a_player_and_an_alliance() -> void:
	assert_eq(reasons(alliance.missing_for_announcing("One")), ["NOT_IN_ALLIANCE"])
	assert_eq((await alliance.older_announcements()).reason, "NOT_IN_ALLIANCE")
	assert_eq((await alliance.announce("One")).reason, "NOT_IN_ALLIANCE")
	assert_eq(_pages_read(), 0)

	client.sign_out()
	line.sent.clear()
	assert_eq(reasons(alliance.missing_for_announcing("One")), [FourXResult.NOT_SIGNED_IN])
	assert_eq((await alliance.older_announcements()).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq((await alliance.announce("One")).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq([alliance.announcements(), alliance.has_older_announcements()], [[], false])
	assert_eq(line.sent, [])


func test_passes_on_any_refusal() -> void:
	server.refuse_next_order("A_CODE_FROM_A_NEWER_ENGINE")
	var result := await alliance.announce("One")

	assert_eq([result.reason, result.message], ["A_CODE_FROM_A_NEWER_ENGINE", "refused on request"])


func test_an_older_page_that_can_not_be_read_changes_nothing() -> void:
	await _lead_ada()
	_write(30)
	_look()
	line.switch_to(Garbler.new())
	var result := await alliance.older_announcements()

	assert_eq(result.reason, FourXResult.ANSWER_UNREADABLE)
	assert_eq(_texts(), _down(30, 11))
	assert_true(alliance.has_older_announcements())


func test_ending_the_alliance_deletes_them() -> void:
	await _lead_ada()
	server.add_announcement(ada, "One")
	_look()
	await alliance.disband()
	assert_eq(alliance.announcements(), [])
	clock.advance(20)
	assert_true((await alliance.found("The Hall", "HALL")).ok)
	_look()

	assert_eq([_texts(), alliance.are_announcements_known()], [[], true])


func test_a_freed_client_leaves_no_announcements_behind() -> void:
	await _lead_ada()
	_write(30)
	server.set_alliance(ada, "")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_play(1, alliance.announcements)
	line.is_cut = true
	_start(alliance.older_announcements)
	_start(alliance.older_announcements)
	clock.advance(1)
	var held := _hold_weakly()
	alliance = null
	client.free()

	for each: WeakRef in held:
		assert_true(each.get_ref() == null)


## A server that says something that nobody can read.
class Garbler:
	extends FourXConnection

	func address() -> String:
		return ""

	func send(_request: Request) -> Answer:
		return Answer.of(200, '{"announcements":[{"id":5}],"next":null}')


## In a function of its own, because a local variable would hold them until the test ends.
func _hold_weakly() -> Array[WeakRef]:
	var announcements := alliance._announcements
	return [
		weakref(alliance),
		weakref(announcements),
		weakref(announcements._feed),
		weakref(announcements._profiles),
		weakref(announcements._older),
	]


## The player leads an alliance with Ada in it.
func _lead_ada() -> void:
	assert_true((await alliance.found("The Hall", "HALL")).ok)
	hall = alliance.mine().id
	server.set_alliance(ada, hall)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	alliance.is_known()
	clock.advance(0)
	line.sent.clear()


## The player is a novice in Ada's alliance.
func _join_ada() -> void:
	hall = server.add_alliance(ada, "The Hall", "HALL")
	server.set_alliance(_own_id(), hall)
	alliance.is_known()
	clock.advance(0)
	line.sent.clear()


## Ada writes so many, one a minute. Their texts are numbers.
func _write(count: int, first: int = 1) -> void:
	for number: int in range(first, first + count):
		server.add_announcement(ada, str(number))
		clock.advance(SECONDS_BETWEEN)


func _down(newest: int, oldest: int) -> Array:
	return range(newest, oldest - 1, -1).map(func(number: int) -> String: return str(number))


## Asks four times a second, like a screen.
func _play(seconds: float, question: Callable) -> void:
	for step: int in int(seconds * 4):
		question.call()
		clock.advance(0.25)


func _look() -> void:
	alliance.announcements()
	clock.advance(0)


func _ask_everything() -> void:
	alliance.announcements()
	alliance.are_announcements_known()
	alliance.has_older_announcements()
	alliance.missing_for_announcing("Hello")


func _texts() -> Array:
	return alliance.announcements().map(
		func(announcement: FourXAnnouncement) -> String: return announcement.text
	)


func _authors() -> Array:
	return alliance.announcements().map(
		func(announcement: FourXAnnouncement) -> String: return announcement.author_name
	)


func _pages_read() -> int:
	return (
		line
		. sent_to(FIRST_PAGE)
		. filter(func(request: RequestScript) -> bool: return not request.is_action())
		. size()
	)


func _orders_sent() -> Array[RequestScript]:
	return line.sent_to(FIRST_PAGE).filter(
		func(request: RequestScript) -> bool: return request.is_action()
	)


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
