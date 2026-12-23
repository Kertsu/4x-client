extends "scenario_test.gd"
## Three players who can all be in one alliance. They play with a pack of their own, because the map
## of the other one has room for two bases.

const WAIT_SECONDS := 20
const SECONDS_UNTIL_SEEN := 30

var ada: OtherPlayer
var bob: OtherPlayer


func pack_folder() -> String:
	return "res://tests/content_for_three"


func test_the_others_stay_in_their_order() -> void:
	await _start()
	await _let_in(ada)
	await _let_in(bob)
	assert_true((await client.alliance.hand_over_to(_id_of(bob))).ok)
	assert_eq(client.alliance.mine().leader_id, _id_of(bob))
	assert_eq(_members(client), [_own_id(), _id_of(ada), _id_of(bob)])

	await _look_later(bob.client)
	assert_true((await bob.client.alliance.kick(_id_of(ada))).ok)
	assert_eq(_members(bob.client), [_own_id(), _id_of(bob)])
	await _look_later(client)
	assert_false(client.alliance.is_ally(_id_of(ada)))
	assert_true(client.alliance.is_ally(_id_of(bob)))

	# When the new leader goes, the one who has been in longest is next.
	assert_true((await bob.client.alliance.leave()).ok)
	await _look_later(client)
	assert_eq(client.alliance.mine().leader_id, _own_id())


func test_a_member_sends_nobody_away() -> void:
	await _start()
	await _let_in(ada)
	await _let_in(bob)
	assert_eq((await ada.client.alliance.kick(_id_of(bob))).reason, "NOT_PERMITTED")
	assert_eq((await ada.client.alliance.hand_over_to(_id_of(bob))).reason, "NOT_PERMITTED")
	assert_eq(_members(ada.client).size(), 3)


func test_a_pack_without_ranks_has_none_to_give() -> void:
	await _start()
	await _let_in(ada)
	var leading := client.alliance
	assert_eq((await leading.set_rank(_id_of(ada), "officer")).reason, "UNKNOWN_RANK")
	assert_eq(reasons(leading.missing_for_rank(_id_of(ada), "officer")), ["UNKNOWN_RANK"])
	assert_eq((await leading.set_title(_id_of(ada), "herald")).reason, "UNKNOWN_TITLE")
	assert_eq(reasons(leading.missing_for_title(_id_of(ada), "herald")), ["UNKNOWN_TITLE"])
	assert_true((await leading.set_title(_id_of(ada), "")).ok)
	assert_eq([leading.can("kick"), leading.mine().members[1].rank_id], [true, ""])

	await _look_later(ada.client)
	assert_false(ada.client.alliance.can("approveRequests"))


func test_who_was_sent_away_sees_no_requests_any_more() -> void:
	await _start()
	await _let_in(ada)
	await _look_later(ada.client)
	assert_true((await bob.client.alliance.ask_to_join(client.alliance.mine().id)).ok)
	await _look_at_requests(ada.client)
	assert_eq(ada.client.alliance.requests()[0].base_id, _id_of(bob))
	assert_true((await client.alliance.kick(_id_of(ada))).ok)

	# The list is old before the alliance is, and the server refuses it.
	await pass_time(10)
	await _look_at_requests(ada.client)
	assert_null(ada.client.alliance.mine())
	assert_eq(ada.client.alliance.requests(), [])
	assert_true((await client.alliance.approve(_id_of(bob))).ok, "the others stay")


func test_ending_it_makes_every_member_wait_and_nobody_else() -> void:
	await _start()
	await _let_in(ada)
	assert_true((await bob.client.alliance.ask_to_join(client.alliance.mine().id)).ok)
	assert_true((await client.alliance.disband()).ok)
	for player: FourXClient in [client, ada.client]:
		assert_eq((await player.alliance.found("Other", "OTH")).reason, "ALLIANCE_COOLDOWN")

	assert_eq((await bob.client.alliance.cancel_request()).reason, "UNKNOWN_REQUEST")
	assert_eq(bob.client.alliance.asked(), "")
	assert_true((await bob.client.alliance.found("The Hall", "HALL")).ok)
	await _look_later(ada.client)
	assert_null(ada.client.alliance.mine())
	assert_false(ada.client.alliance.is_ally(_own_id()))


func test_three_wait_after_the_end() -> void:
	await _start()
	await _let_in(ada)
	await _let_in(bob)
	assert_true((await client.alliance.disband()).ok)
	await pass_time(WAIT_SECONDS - 0.1)
	for player: FourXClient in [client, ada.client, bob.client]:
		assert_eq((await player.alliance.found("Other", "OTH")).reason, "ALLIANCE_COOLDOWN")
	await pass_time(0.1)
	assert_true((await bob.client.alliance.found("Other", "OTH")).ok)


## Two who came in at the same moment are in any order on the engine.
func _start() -> void:
	await client.sign_in()
	ada = join()
	await ada.client.sign_in()
	bob = join()
	await bob.client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await pass_time(1)


func _let_in(player: OtherPlayer) -> void:
	await let_into_alliance(player, client)
	await pass_time(1)


## Long enough for the client to look for what others did.
func _look_later(player: FourXClient) -> void:
	await pass_time(SECONDS_UNTIL_SEEN)
	player.alliance.is_known()
	await pass_time(0)


## The list comes first, and then the profile. A refused list makes the client look at the alliance.
func _look_at_requests(player: FourXClient) -> void:
	for step: int in 3:
		player.alliance.requests()
		await pass_time(0.1)


func _members(player: FourXClient) -> Array[String]:
	var ids: Array[String] = []
	for member: FourXAllianceMember in player.alliance.mine().members:
		ids.append(member.base_id)
	return ids


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
