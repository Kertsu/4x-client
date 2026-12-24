extends "support/client_test.gd"
## Ranks and titles in the player's alliance, and what the client makes of them.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_UNTIL_OLD := 30

var alliance: FourXAlliances
## Ada and Bob, by the ids of their bases.
var ada: String
var bob: String


## With room for many players, and for three in an alliance.
func pack_folder() -> String:
	return "res://tests/content_with_ranks"


func before_each() -> void:
	super()
	alliance = client.alliance
	await client.sign_in()
	ada = server.add_player("Ada")
	bob = server.add_player("Bob")
	line.sent.clear()


func test_the_pack_says_which_ranks_and_titles_there_are() -> void:
	assert_eq(alliance.rank_ids(), ["novice", "elder", "officer"])
	assert_eq(alliance.title_ids(), ["herald", "quartermaster"])
	var novice := alliance.find_rank("novice")
	assert_eq([novice.id, novice.cap, novice.permissions], ["novice", 1, []])
	var elder := alliance.find_rank("elder")
	assert_eq([elder.cap, elder.permissions], [elder.NO_CAP, ["approveRequests", "kick"]])
	assert_true(elder.permissions.is_read_only())
	var post := alliance.find_title("quartermaster")
	assert_eq([post.id, post.seats, post.min_rank_id], ["quartermaster", 1, "elder"])
	assert_eq(alliance.find_title("herald").min_rank_id, "")
	assert_null(alliance.find_rank("fool"))
	assert_null(alliance.find_title("fool"))


func test_gives_a_rank_and_a_title() -> void:
	await _lead_both()
	line.sent.clear()
	assert_true((await alliance.set_rank(ada, "officer")).ok)
	assert_eq(_seat_of(ada), ["officer", ""], "it is there with the result")
	assert_true((await alliance.set_title(ada, "herald")).ok)
	assert_eq(_seat_of(ada), ["officer", "herald"])
	assert_true((await alliance.set_title(ada, "")).ok)
	assert_eq(_seat_of(ada), ["officer", ""])

	var sent := line.sent.filter(func(each: RequestScript) -> bool: return each.is_action())
	assert_eq(
		sent.map(func(each: RequestScript) -> Array: return [each.path.get_file(), each.body]),
		[
			["rank", {"baseId": ada, "rankId": "officer"}],
			["title", {"baseId": ada, "titleId": "herald"}],
			["title", {"baseId": ada, "titleId": null}],
		]
	)


func test_may_do_nothing_before_the_alliance_is_known() -> void:
	server.add_alliance(_own_id(), "The Hall", "HALL")
	assert_false(alliance.can("kick"))
	assert_eq(reasons(alliance.missing_for_kicking(ada)), ["NOT_IN_ALLIANCE"])
	assert_eq(reasons(alliance.missing_for_rank(ada, "elder")), ["NOT_IN_ALLIANCE"])
	assert_eq(reasons(alliance.missing_for_title(ada, "")), ["NOT_IN_ALLIANCE"])
	assert_eq(reasons(alliance.missing_for_approving()), ["NOT_IN_ALLIANCE"])
	clock.advance(0)
	assert_true(alliance.can("kick"))

	await alliance.leave()
	assert_false(alliance.can("kick"))


func test_needs_a_player() -> void:
	client.sign_out()
	assert_false(alliance.can("kick"))
	for missing: Array[FourXMissing] in [
		alliance.missing_for_kicking(ada),
		alliance.missing_for_rank(ada, "elder"),
		alliance.missing_for_title(ada, "herald"),
	]:
		assert_eq(reasons(missing), [FourXResult.NOT_SIGNED_IN])
	assert_eq((await alliance.set_rank(ada, "elder")).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq((await alliance.set_title(ada, "")).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(alliance.rank_ids().size(), 3, "the pack is there all the same")


func test_passes_on_any_refusal() -> void:
	for order: Callable in [
		alliance.set_rank.bind(ada, "elder"), alliance.set_title.bind(ada, "herald")
	]:
		server.refuse_next_order("A_CODE_FROM_A_NEWER_ENGINE")
		var result: FourXResult = await order.call()
		assert_eq(result.reason, "A_CODE_FROM_A_NEWER_ENGINE")


## The leader gives the player a rank, and nobody tells the client.
func test_another_rank_shows_within_half_a_minute() -> void:
	await _join_ada_with_bob()
	assert_eq([alliance.can("kick"), _seat_of(_own_id())], [false, ["novice", ""]])
	assert_eq(
		reasons(alliance.missing_for_approving()), ["NOT_PERMITTED", "ALLIANCE_FULL", "RANK_FULL"]
	)
	server.set_alliance_rank(_own_id(), "officer", "herald")
	var told: Array[Array] = []
	alliance.changed.connect(
		func() -> void: told.append([alliance.can("kick"), _seat_of(_own_id())])
	)
	_play(SECONDS_UNTIL_OLD + 1)

	assert_eq(told, [[true, ["officer", "herald"]]])
	assert_eq(reasons(alliance.missing_for_approving()), ["ALLIANCE_FULL"])
	assert_eq(alliance.missing_for_kicking(bob), [])
	assert_eq(reasons(alliance.missing_for_kicking(ada)), ["NOT_PERMITTED"])


func test_hears_at_once_of_a_rank_from_the_fake_server() -> void:
	await _join_ada_with_bob()
	line.has_doorbell = true
	server.set_alliance_rank(_own_id(), "elder")
	alliance.is_known()
	clock.advance(0)

	assert_eq(_seat_of(_own_id()), ["elder", ""])


## It shows neither ranks nor titles.
func test_another_rank_leaves_the_map_alone() -> void:
	await _join_ada_with_bob()
	_play(SECONDS_UNTIL_OLD - 1)
	client.map.is_known()
	clock.advance(0.5)
	server.set_alliance_rank(bob, "officer", "herald")
	line.sent.clear()
	clock.advance(1)
	alliance.is_known()
	clock.advance(0.1)
	assert_eq(_seat_of(bob), ["officer", "herald"])
	client.map.is_known()
	clock.advance(0.1)

	assert_eq(line.sent.size(), 1, "only the alliance")


## The key sees to that. Without it, the second would be about somebody who isn't there any more.
func test_a_lost_answer_gives_a_rank_once() -> void:
	await _lead_both()
	line.sent.clear()
	line.lost_answers = 2
	@warning_ignore("missing_await")
	alliance.set_rank(ada, "officer")
	clock.advance(5)

	var sent := line.sent_to("/alliance/rank")
	assert_eq([sent.size(), sent[1].key, sent[2].key], [3, sent[0].key, sent[0].key])
	assert_ne(sent[0].key, "")
	assert_eq(_seat_of(ada), ["officer", ""])


## The player leads an alliance with Ada and Bob, who are elders.
func _lead_both() -> void:
	assert_true((await alliance.found("The Hall", "HALL")).ok)
	for base_id: String in [ada, bob]:
		clock.advance(1)
		server.set_alliance(base_id, alliance.mine().id)
		server.set_alliance_rank(base_id, "elder")
	_look()


## The player is a novice in Ada's alliance, and Bob is an elder.
func _join_ada_with_bob() -> void:
	var hall := server.add_alliance(ada, "The Hall", "HALL")
	server.set_alliance(bob, hall)
	server.set_alliance_rank(bob, "elder")
	clock.advance(1)
	server.set_alliance(_own_id(), hall)
	_look()


## Asks four times a second, like a screen.
func _play(seconds: float) -> void:
	for step: int in int(seconds * 4):
		alliance.is_known()
		clock.advance(0.25)


func _look() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	alliance.is_known()
	clock.advance(0)


## The rank and the title.
func _seat_of(base_id: String) -> Array[String]:
	for member: FourXAllianceMember in alliance.mine().members:
		if member.base_id == base_id:
			return [member.rank_id, member.title_id]
	return []


func _own_id() -> String:
	return sessions.find_session("line").base_id
