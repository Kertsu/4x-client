extends "scenario_test.gd"
## What the inbox says about who joined an alliance. More players come here than the map of the
## others has room for.

const JOINED := "alliance.memberJoined"
const MOST_SHOWN := 10
## Until somebody who has left may join again.
const WAIT_SECONDS := 20


func pack_folder() -> String:
	return "res://tests/content_with_room"


func test_every_member_hears_of_a_new_one() -> void:
	var ada := await _start_with_other()
	assert_eq(await _inbox_of(client), [], "nobody has joined the one who founded it")
	await let_into_alliance(ada, client)
	var joined_ms := clock.wall_ms()
	await pass_time(1)

	for player: FourXClient in [client, ada.client]:
		var inbox := await _inbox_of(player)
		assert_eq(inbox.size(), 1)
		assert_eq([inbox[0].kind, inbox[0].happened_ms], [JOINED, joined_ms])
		assert_eq(str(inbox[0].payload.allianceId), client.alliance.mine().id)
		assert_eq(str(inbox[0].payload.baseId), _id_of(ada))
		assert_eq(str(inbox[0].payload.joinedBy), "request")
		assert_eq([inbox[0].is_read, player.reports.unread_count()], [false, 1])


func test_who_joins_again_takes_the_place_of_their_report() -> void:
	var ada := await _start_with_other()
	await let_into_alliance(ada, client)
	var first := (await _inbox_of(client))[0]
	assert_true((await client.reports.mark_read(first.id)).ok)
	assert_true((await ada.client.alliance.leave()).ok)
	await pass_time(WAIT_SECONDS)
	await let_into_alliance(ada, client)

	for player: FourXClient in [client, ada.client]:
		var inbox := await _inbox_of(player)
		assert_eq([inbox.size(), inbox[0].is_read], [1, false])
		assert_eq(inbox[0].happened_ms, clock.wall_ms())
		assert_ne(inbox[0].id, first.id)


func test_joining_another_alliance_takes_that_place_too() -> void:
	var ada := await _start_with_other()
	var bob := await _add_other()
	assert_true((await bob.client.alliance.found("Other", "OTH")).ok)
	await let_into_alliance(ada, client)
	assert_true((await ada.client.alliance.leave()).ok)
	await pass_time(WAIT_SECONDS)
	await let_into_alliance(ada, bob.client)

	var halls: Array[String] = []
	for player: FourXClient in [client, ada.client, bob.client]:
		var inbox := await _inbox_of(player)
		assert_eq(inbox.size(), 1)
		halls.append(str(inbox[0].payload.allianceId))
	var other_hall := bob.client.alliance.mine().id
	assert_eq(halls, [client.alliance.mine().id, other_hall, other_hall])


func test_the_inbox_shows_ten_of_them() -> void:
	await _start()
	var others: Array[OtherPlayer] = []
	var ids: Array[String] = []
	for count: int in MOST_SHOWN:
		others.append(await _add_other())
		ids.append(_id_of(others[-1]))
		await _join_and_leave(others[-1])
	assert_eq(_newcomers_in(await _inbox_of(client)), ids)
	assert_true((await client.reports.mark_all_read()).ok)

	# Another one takes the place of the oldest.
	others.append(await _add_other())
	ids.append(_id_of(others[-1]))
	await _join_and_leave(others[-1])
	ids.remove_at(0)
	assert_eq(_newcomers_in(await _inbox_of(client)), ids)
	assert_eq(client.reports.unread_count(), 1)

	# Somebody who is there already takes their own, and the oldest stays.
	await pass_time(WAIT_SECONDS)
	await _join_and_leave(others[5])
	ids.erase(_id_of(others[5]))
	ids.append(_id_of(others[5]))
	assert_eq(_newcomers_in(await _inbox_of(client)), ids)
	assert_eq(client.reports.unread_count(), 2)


func _start() -> void:
	await client.sign_in()
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	await pass_time(1)


func _start_with_other() -> OtherPlayer:
	await _start()
	return await _add_other()


func _add_other() -> OtherPlayer:
	var other := join()
	await other.client.sign_in()
	return other


## There is room for one at a time.
func _join_and_leave(other: OtherPlayer) -> void:
	await let_into_alliance(other, client)
	assert_true((await other.client.alliance.leave()).ok)
	await pass_time(1)


func _inbox_of(player: FourXClient) -> Array[FourXReport]:
	player.notification(NOTIFICATION_APPLICATION_RESUMED)
	player.reports.all()
	await pass_time(0)
	return player.reports.all()


## Whom the reports are about, the oldest first.
func _newcomers_in(inbox: Array[FourXReport]) -> Array[String]:
	var ids: Array[String] = []
	for report: FourXReport in inbox:
		ids.push_front(str(report.payload.baseId))
	return ids


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
