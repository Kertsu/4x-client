extends "scenario_test.gd"
## Ranks and titles in an alliance of three: giving them, what they let a member do, and what
## becomes of them when somebody else leads. They play with a pack of their own, because the others
## have no ranks.

const SECONDS_UNTIL_SEEN := 30

## Of the right form, and nobody has it.
const NOBODY := "12345678-1234-4123-8123-123456789abc"

var ada: OtherPlayer
var bob: OtherPlayer


func pack_folder() -> String:
	return "res://tests/content_with_ranks"


func test_new_members_get_the_lowest_rank() -> void:
	await _start()
	await _let_in(ada)
	assert_eq(_seats(client), [["", ""], ["novice", ""]])

	# There is one seat for them, and the request stays.
	assert_true((await bob.client.alliance.ask_to_join(client.alliance.mine().id)).ok)
	await _expect_refusal_to_approve(client, _id_of(bob), "RANK_FULL")
	assert_true((await client.alliance.set_rank(_id_of(ada), "elder")).ok)
	assert_eq(client.alliance.missing_for_approving(), [])
	assert_true((await client.alliance.approve(_id_of(bob))).ok)
	assert_eq(_seats(client), [["", ""], ["elder", ""], ["novice", ""]])

	# An alliance without room comes before a rank without room.
	var cleo := join()
	await cleo.client.sign_in()
	assert_true((await cleo.client.alliance.ask_to_join(client.alliance.mine().id)).ok)
	await _expect_refusal_to_approve(client, _id_of(cleo), "ALLIANCE_FULL")


func test_gives_ranks_and_titles() -> void:
	await _start_together()
	for rank_id: String in ["officer", "novice", "elder", "elder"]:
		assert_eq(client.alliance.missing_for_rank(_id_of(bob), rank_id), [])
		assert_true((await client.alliance.set_rank(_id_of(bob), rank_id)).ok)
		assert_eq(_seats(client)[2], [rank_id, ""])
	for title_id: String in ["herald", "quartermaster", "quartermaster", "", ""]:
		assert_eq(client.alliance.missing_for_title(_id_of(bob), title_id), [])
		assert_true((await client.alliance.set_title(_id_of(bob), title_id)).ok)
		assert_eq(_seats(client)[2], ["elder", title_id])

	# Every player can see them.
	await client.alliance.set_title(_id_of(bob), "herald")
	await _look_later(ada.client)
	assert_eq(_seats(ada.client), [["", ""], ["elder", ""], ["elder", "herald"]])
	var lookup := await ada.client.alliance.look_up(client.alliance.mine().id)
	assert_eq(lookup.alliance.members[2].title_id, "herald")


func test_takes_the_id_of_a_member_in_capital_letters() -> void:
	await _start_together()
	assert_true((await client.alliance.set_rank(_id_of(bob).to_upper(), "elder")).ok)
	assert_true((await client.alliance.set_title(_id_of(bob).to_upper(), "herald")).ok)

	assert_eq(_seats(client)[2], ["elder", "herald"])


func test_a_full_rank_takes_nobody_else() -> void:
	await _start_together()
	await client.alliance.set_rank(_id_of(ada), "officer")
	await _expect_refusal_of_rank(client, _id_of(bob), "officer", "RANK_FULL")
	# Whoever has it can get it again.
	assert_eq(client.alliance.missing_for_rank(_id_of(ada), "officer"), [])
	assert_true((await client.alliance.set_rank(_id_of(ada), "officer")).ok)

	await client.alliance.set_rank(_id_of(ada), "elder")
	assert_true((await client.alliance.set_rank(_id_of(bob), "officer")).ok)


func test_a_title_needs_a_rank_and_a_seat() -> void:
	await _start_together()
	await client.alliance.set_title(_id_of(ada), "quartermaster")
	await client.alliance.set_rank(_id_of(bob), "novice")
	await _expect_refusal_of_title(client, _id_of(bob), "quartermaster", "RANK_TOO_LOW")
	assert_eq(
		reasons(client.alliance.missing_for_title(_id_of(bob), "quartermaster")),
		["RANK_TOO_LOW", "TITLE_FULL"]
	)
	await client.alliance.set_rank(_id_of(bob), "elder")
	await _expect_refusal_of_title(client, _id_of(bob), "quartermaster", "TITLE_FULL")

	# The seat is free with the title taken away, and with a rank that is too low for it.
	await client.alliance.set_title(_id_of(ada), "")
	assert_true((await client.alliance.set_title(_id_of(bob), "quartermaster")).ok)
	assert_true((await client.alliance.set_rank(_id_of(bob), "officer")).ok)
	assert_eq(_seats(client)[2], ["officer", "quartermaster"])
	assert_true((await client.alliance.set_rank(_id_of(bob), "novice")).ok)
	assert_eq(_seats(client)[2], ["novice", ""])
	assert_true((await client.alliance.set_title(_id_of(ada), "quartermaster")).ok)

	# One that needs no rank stays.
	await client.alliance.set_title(_id_of(bob), "herald")
	await client.alliance.set_rank(_id_of(bob), "elder")
	await client.alliance.set_rank(_id_of(bob), "novice")
	assert_eq(_seats(client)[2], ["novice", "herald"])


func test_refuses_in_the_engines_order() -> void:
	await _start()
	assert_eq((await client.alliance.set_rank("nobody", "fool")).reason, "BAD_REQUEST")
	assert_eq((await client.alliance.set_title("nobody", "fool")).reason, "BAD_REQUEST")
	await _expect_refusals(ada.client, NOBODY, "fool", "NOT_IN_ALLIANCE", "NOT_IN_ALLIANCE")

	await _let_in(ada)
	await _look_later(ada.client)
	await _expect_refusals(ada.client, NOBODY, "fool", "NOT_PERMITTED", "NOT_PERMITTED")
	await _expect_refusals(ada.client, _id_of(ada), "", "NOT_PERMITTED", "NOT_PERMITTED")
	for base_id: String in [NOBODY, _own_id(), _id_of(bob)]:
		await _expect_refusals(client, base_id, "fool", "UNKNOWN_MEMBER", "UNKNOWN_MEMBER")
		await _expect_refusal_of_rank(client, base_id, "novice", "UNKNOWN_MEMBER")
		await _expect_refusal_of_title(client, base_id, "", "UNKNOWN_MEMBER")
	await _expect_refusals(client, _id_of(ada), "fool", "UNKNOWN_RANK", "UNKNOWN_TITLE")
	await _expect_refusal_of_rank(client, _id_of(ada), "", "UNKNOWN_RANK")

	# Somebody who has just left.
	assert_true((await ada.client.alliance.leave()).ok)
	assert_eq((await client.alliance.set_rank(_id_of(ada), "elder")).reason, "UNKNOWN_MEMBER")
	await _expect_refusals(client, _id_of(ada), "herald", "UNKNOWN_MEMBER", "UNKNOWN_MEMBER")


func test_a_rank_lets_a_member_decide_who_comes_in() -> void:
	await _start()
	await _let_in(ada)
	assert_true((await bob.client.alliance.ask_to_join(client.alliance.mine().id)).ok)
	await _look_later(ada.client)
	assert_false(ada.client.alliance.can("approveRequests"))
	await _expect_refusal_to_approve(ada.client, _id_of(bob), "NOT_PERMITTED")
	assert_eq((await ada.client.alliance.reject(_id_of(bob))).reason, "NOT_PERMITTED")

	await client.alliance.set_rank(_id_of(ada), "elder")
	await _look_later(ada.client)
	assert_true(ada.client.alliance.can("approveRequests"))
	assert_true((await ada.client.alliance.reject(_id_of(bob))).ok)
	assert_true((await bob.client.alliance.ask_to_join(client.alliance.mine().id)).ok)
	assert_eq(ada.client.alliance.missing_for_approving(), [])
	assert_true((await ada.client.alliance.approve(_id_of(bob))).ok)
	assert_eq(_seats(ada.client), [["", ""], ["elder", ""], ["novice", ""]])


func test_a_member_sends_only_lower_ranks_away() -> void:
	await _start_together()
	await _look_later(ada.client)
	await _expect_refusal_to_kick(ada.client, _id_of(bob), "NOT_PERMITTED")
	await _expect_refusal_to_kick(ada.client, _own_id(), "NOT_PERMITTED")
	await _expect_refusal_to_kick(ada.client, _id_of(ada), "UNKNOWN_MEMBER")
	await _expect_refusal_to_kick(ada.client, NOBODY, "UNKNOWN_MEMBER")
	await _expect_refusal_to_kick(client, _own_id(), "UNKNOWN_MEMBER")
	await client.alliance.set_rank(_id_of(bob), "officer")
	await _look_later(ada.client)
	await _expect_refusal_to_kick(ada.client, _id_of(bob), "NOT_PERMITTED")

	await client.alliance.set_rank(_id_of(ada), "novice")
	await _look_later(ada.client)
	await _expect_refusal_to_kick(ada.client, NOBODY, "NOT_PERMITTED")
	await _look_later(bob.client)
	assert_eq(bob.client.alliance.missing_for_kicking(_id_of(ada)), [])
	assert_true((await bob.client.alliance.kick(_id_of(ada))).ok)
	assert_eq(_seats(bob.client), [["", ""], ["officer", ""]])
	# The seat of a novice is free again.
	assert_eq(bob.client.alliance.missing_for_approving(), [])
	assert_eq(client.alliance.missing_for_kicking(_id_of(bob)), [])
	assert_true((await client.alliance.kick(_id_of(bob))).ok)


func test_whoever_comes_back_starts_anew() -> void:
	await _start_together()
	await client.alliance.set_rank(_id_of(ada), "officer")
	await client.alliance.set_title(_id_of(ada), "herald")
	assert_true((await ada.client.alliance.leave()).ok)
	assert_true((await client.alliance.set_rank(_id_of(bob), "officer")).ok)
	assert_true((await client.alliance.set_title(_id_of(bob), "herald")).ok)
	await pass_time(20)
	await _let_in(ada)
	assert_eq(_members(client), [_own_id(), _id_of(bob), _id_of(ada)])
	assert_eq(_seats(client), [["", ""], ["officer", "herald"], ["novice", ""]])


func test_the_old_leader_gets_the_rank_of_the_new_one() -> void:
	await _start_together()
	await client.alliance.set_rank(_id_of(bob), "officer")
	await client.alliance.set_title(_id_of(bob), "quartermaster")
	assert_true((await client.alliance.hand_over_to(_id_of(bob))).ok)
	assert_eq(_seats(client), [["officer", ""], ["elder", ""], ["", ""]])

	assert_true(client.alliance.can("postAnnouncements"))
	assert_false(client.alliance.can("editIdentity"))
	await _expect_refusal_of_rank(client, _id_of(ada), "novice", "NOT_PERMITTED")
	assert_eq(client.alliance.missing_for_kicking(_id_of(ada)), [])
	assert_true((await client.alliance.kick(_id_of(ada))).ok)
	await _look_later(bob.client)
	assert_true(bob.client.alliance.can("editIdentity"))
	assert_true((await bob.client.alliance.set_rank(_own_id(), "novice")).ok)


func test_the_highest_rank_leads_next() -> void:
	await _start_together()
	await client.alliance.set_rank(_id_of(bob), "officer")
	await client.alliance.set_title(_id_of(bob), "herald")
	assert_true((await client.alliance.leave()).ok)
	await _look_later(bob.client)
	assert_eq(bob.client.alliance.mine().leader_id, _id_of(bob))
	assert_eq(_seats(bob.client), [["elder", ""], ["", ""]])


func test_of_one_rank_the_longest_leads_next() -> void:
	await _start_together()
	assert_true((await client.alliance.leave()).ok)
	await _look_later(bob.client)
	assert_eq(bob.client.alliance.mine().leader_id, _id_of(ada))
	assert_eq(_seats(bob.client), [["", ""], ["elder", ""]])


func test_no_lost_answer_gives_anything_twice() -> void:
	await _start_together()
	await _lose_the_answer_to(client.alliance.set_rank.bind(_id_of(ada), "officer"))
	await _lose_the_answer_to(client.alliance.set_title.bind(_id_of(ada), "herald"))
	await _lose_the_answer_to(client.alliance.set_title.bind(_id_of(ada), ""))
	await _lose_the_answer_to(client.alliance.set_title.bind(_id_of(ada), "quartermaster"))
	assert_eq(_seats(client)[1], ["officer", "quartermaster"])


## Three players on the server, and the first one leads an alliance. Two who came in at the same
## moment are in any order on the engine.
func _start() -> void:
	await client.sign_in()
	ada = join()
	await ada.client.sign_in()
	bob = join()
	await bob.client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await pass_time(1)


## The others are both in it, as elders.
func _start_together() -> void:
	await _start()
	for player: OtherPlayer in [ada, bob]:
		await _let_in(player)
		assert_true((await client.alliance.set_rank(_id_of(player), "elder")).ok)


func _let_in(player: OtherPlayer) -> void:
	await let_into_alliance(player, client)
	await pass_time(1)


## Long enough for the client to look for what others did.
func _look_later(player: FourXClient) -> void:
	await pass_time(SECONDS_UNTIL_SEEN)
	player.alliance.is_known()
	await pass_time(0)


## The same id for a rank and for a title.
func _expect_refusals(
	player: FourXClient, base_id: String, id: String, for_rank: String, for_title: String
) -> void:
	await _expect_refusal_of_rank(player, base_id, id, for_rank)
	await _expect_refusal_of_title(player, base_id, id, for_title)


func _expect_refusal_of_rank(
	player: FourXClient, base_id: String, rank_id: String, reason: String
) -> void:
	var missing := player.alliance.missing_for_rank(base_id, rank_id)
	_expect(missing, await player.alliance.set_rank(base_id, rank_id), reason)


func _expect_refusal_of_title(
	player: FourXClient, base_id: String, title_id: String, reason: String
) -> void:
	var missing := player.alliance.missing_for_title(base_id, title_id)
	_expect(missing, await player.alliance.set_title(base_id, title_id), reason)


func _expect_refusal_to_kick(player: FourXClient, base_id: String, reason: String) -> void:
	var missing := player.alliance.missing_for_kicking(base_id)
	_expect(missing, await player.alliance.kick(base_id), reason)


func _expect_refusal_to_approve(player: FourXClient, base_id: String, reason: String) -> void:
	var missing := player.alliance.missing_for_approving()
	_expect(missing, await player.alliance.approve(base_id), reason)


## The server refuses for the first thing that the client said was missing.
func _expect(missing: Array[FourXMissing], result: FourXResult, reason: String) -> void:
	assert_eq([result.reason, reasons(missing).slice(0, 1)], [reason, [reason]])


func _lose_the_answer_to(order: Callable) -> void:
	line.lost_answers = 1
	start(order)
	await pass_time(5)
	assert_true(results[-1].ok, results[-1].reason)


## The rank and the title of everybody, who has been in longest first.
func _seats(player: FourXClient) -> Array[Array]:
	var seats: Array[Array] = []
	for member: FourXAllianceMember in player.alliance.mine().members:
		seats.append([member.rank_id, member.title_id])
	return seats


func _members(player: FourXClient) -> Array[String]:
	var ids: Array[String] = []
	for member: FourXAllianceMember in player.alliance.mine().members:
		ids.append(member.base_id)
	return ids


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
