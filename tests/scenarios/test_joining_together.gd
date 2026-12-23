extends "scenario_test.gd"
## Three players and an alliance with room for two. They play with a pack of their own, because the
## map of the other one has room for two bases.

const SECONDS_UNTIL_SEEN := 10

var ada: OtherPlayer
var bob: OtherPlayer


func pack_folder() -> String:
	return "res://tests/content_with_room"


func test_a_full_alliance_keeps_the_request() -> void:
	await _start()
	await _found()
	await _ask(ada, client)
	await pass_time(1)
	await _ask(bob, client)
	await _look_at_requests(client)
	assert_eq(_asking(client), [_id_of(ada), _id_of(bob)])
	assert_eq(_names_asking(client), [_name_of(ada), _name_of(bob)])

	assert_true((await client.alliance.approve(_id_of(ada))).ok)
	var missing := client.alliance.missing_for_approving()[0]
	assert_eq([missing.reason, missing.needed, missing.available], ["ALLIANCE_FULL", 2, 2])
	assert_eq((await client.alliance.approve(_id_of(bob))).reason, "ALLIANCE_FULL")
	assert_eq(_asking(client), [_id_of(bob)])
	assert_eq(_names_asking(client), [_name_of(bob)])

	await ada.client.alliance.leave()
	assert_true((await client.alliance.approve(_id_of(bob))).ok)
	assert_true(client.alliance.is_ally(_id_of(bob)))
	assert_false(client.alliance.is_ally(_id_of(ada)))


func test_turns_somebody_away_from_a_full_alliance() -> void:
	await _start()
	await _found()
	await let_into_alliance(ada, client)
	await _ask(bob, client)
	assert_eq(reasons(client.alliance.missing_for_approving()), ["ALLIANCE_FULL"])
	assert_true((await client.alliance.reject(_id_of(bob))).ok)
	assert_eq(_asking(client), [])


func test_asking_another_one_replaces_the_request() -> void:
	await _start()
	await _found()
	await ada.client.alliance.found("Other", "OTH")
	await pass_time(1)
	await _ask(bob, client)
	await _look_at_requests(client)
	assert_eq(_asking(client), [_id_of(bob)])
	await _ask(bob, ada.client)
	assert_eq(bob.client.alliance.asked(), ada.client.alliance.mine().id)

	assert_eq((await client.alliance.approve(_id_of(bob))).reason, "UNKNOWN_REQUEST")
	assert_eq(client.alliance.requests(), [])
	assert_true((await ada.client.alliance.approve(_id_of(bob))).ok)
	await pass_time(SECONDS_UNTIL_SEEN)
	bob.client.alliance.asked()
	await pass_time(0)
	assert_eq(bob.client.alliance.mine().name, "Other")


func test_a_member_sees_who_asks_and_may_not_decide() -> void:
	await _start()
	await _found()
	await let_into_alliance(ada, client)
	await _ask(bob, client)
	await _look_at_member(ada.client)
	await _look_at_requests(ada.client)
	assert_eq(_names_asking(ada.client), [_name_of(bob)])
	assert_eq((await ada.client.alliance.approve(_id_of(bob))).reason, "NOT_PERMITTED")
	assert_eq((await ada.client.alliance.reject(_id_of(bob))).reason, "NOT_PERMITTED")

	# Who leads it next may.
	await client.alliance.leave()
	assert_true((await ada.client.alliance.approve(_id_of(bob))).ok)
	assert_eq(ada.client.alliance.mine().members.size(), 2)


func test_turning_one_away_leaves_the_others() -> void:
	await _start()
	await _found()
	await _ask(ada, client)
	await pass_time(1)
	await _ask(bob, client)
	await pass_time(1)
	# Asking again goes to the end.
	await _ask(ada, client)
	await _look_at_requests(client)
	assert_eq(_asking(client), [_id_of(bob), _id_of(ada)])
	assert_true((await client.alliance.reject(_id_of(bob))).ok)
	assert_eq(_asking(client), [_id_of(ada)])


func _start() -> void:
	await client.sign_in()
	ada = join()
	await ada.client.sign_in()
	bob = join()
	await bob.client.sign_in()
	for each: OtherPlayer in [ada, bob]:
		each.client.profile.is_known()
	await pass_time(0)


## Two who came in at the same moment are in any order on the engine.
func _found() -> void:
	await client.alliance.found("The Hall", "HALL")
	await pass_time(1)


func _ask(player: OtherPlayer, leader: FourXClient) -> void:
	assert_true((await player.client.alliance.ask_to_join(leader.alliance.mine().id)).ok)


func _look_at_member(player: FourXClient) -> void:
	player.notification(NOTIFICATION_APPLICATION_RESUMED)
	player.alliance.is_known()
	await pass_time(0)


## The list comes first, and then one profile after the other.
func _look_at_requests(player: FourXClient) -> void:
	for step: int in 3:
		player.alliance.requests()
		await pass_time(0.1)


func _asking(player: FourXClient) -> Array[String]:
	var ids: Array[String] = []
	for request: FourXJoinRequest in player.alliance.requests():
		ids.append(request.base_id)
	return ids


func _names_asking(player: FourXClient) -> Array[String]:
	var names: Array[String] = []
	for request: FourXJoinRequest in player.alliance.requests():
		names.append(request.name)
	return names


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id


func _name_of(player: OtherPlayer) -> String:
	return player.client.profile.name()
