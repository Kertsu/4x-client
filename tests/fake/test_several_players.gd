extends "../support/client_test.gd"
## Several players on one fake server, and whom its calls act on. What they get for playing is in
## the scenarios.

var other: OtherPlayer


func before_each() -> void:
	super()
	line.has_doorbell = true
	other = add_player(server)
	other.line.has_doorbell = true


func test_acts_on_the_player_who_signed_in_last() -> void:
	await client.sign_in()
	await other.client.sign_in()
	server.set_amount("food", 640)
	server.set_level("barracks", 2)
	server.set_units("guard", 12)
	server.set_items("permit", 3)
	server.set_research("archery", 1)
	server.add_build("hall", 5)
	server.add_training("guard", 6, 5)
	server.add_research("logistics", 5)
	server.set_streak(4)

	assert_eq(other.client.amount_of("food"), 640)
	assert_eq(other.client.level_of("barracks"), 2)
	assert_eq(other.client.units_of("guard"), 12)
	assert_eq(other.client.items_of("permit"), 3)
	assert_eq(reasons(other.client.missing_for_training("archer", 3)), ["TRAINING_BUSY"])
	assert_eq(other.client.builds().size(), 1)
	assert_eq(other.client.researches().size(), 1)
	assert_eq(client.amount_of("food"), 100)
	assert_eq(client.level_of("barracks"), 0)
	assert_eq(client.units_of("guard"), 0)
	assert_eq(client.items_of("permit"), 0)
	assert_eq(client.builds().size(), 0)
	assert_eq(client.trainings().size(), 0)
	assert_eq(client.researches().size(), 0)

	for player: FourXClient in [client, other.client]:
		assert_false(player.daily_reward.is_known())
	clock.advance(0)
	assert_eq(other.client.daily_reward.streak(), 4)
	assert_eq(client.daily_reward.streak(), 0)

	server.fill_storage()
	assert_eq(other.client.amount_of("food"), 1000)
	assert_eq(client.amount_of("food"), 100)


func test_acts_on_a_player_again_who_signs_in_again() -> void:
	await client.sign_in()
	await other.client.sign_in()
	server.end_session()
	await other.client.sign_in()
	assert_eq(ended, [])

	var other_phone := make_client()
	var session := sessions.find_session("line")
	# With it the phone would go on with the session it has, and that is no sign-in.
	session.refresh_token = ""
	sessions.save_session("line", session)
	await other_phone.sign_in()
	server.set_amount("food", 640)

	assert_eq(other_phone.amount_of("food"), 640)
	assert_eq(other.client.amount_of("food"), 100)


## Else it would change by itself every quarter of an hour.
func test_a_new_token_is_not_a_sign_in() -> void:
	await client.sign_in()
	clock.advance(600)
	await other.client.sign_in()
	clock.advance(600)
	assert_eq(line.sent_to("/auth/refresh").size(), 1)
	assert_eq(other.line.sent_to("/auth/refresh").size(), 0)

	server.set_level("hall", 3)
	assert_eq(other.client.level_of("hall"), 3)
	assert_eq(client.level_of("hall"), 1)


func test_what_was_prepared_is_for_the_first_player() -> void:
	server.set_amount("wood", 640)
	server.refuse_next_order("QUEUE_BUSY")
	await client.sign_in()
	await other.client.sign_in()

	assert_eq(client.amount_of("wood"), 640)
	assert_eq(other.client.amount_of("wood"), 300)
	assert_true((await other.client.upgrade("farm")).ok)
	assert_eq((await client.upgrade("farm")).reason, "QUEUE_BUSY")


func test_founds_a_base_for_each_of_two_who_sign_in_at_once() -> void:
	server.answer_delay_seconds = 1
	for player: FourXClient in [client, other.client]:
		@warning_ignore("missing_await")
		player.sign_in()
	clock.advance(2)

	assert_true(client.is_signed_in())
	assert_true(other.client.is_signed_in())
	assert_ne(sessions.find_session("line").base_id, other.sessions.find_session("line").base_id)


func test_ends_the_session_of_one_player() -> void:
	await client.sign_in()
	await other.client.sign_in()
	server.end_session("sign-out-everywhere")

	assert_eq(other.ended, ["sign-out-everywhere"])
	assert_eq(ended, [])
	assert_true((await client.upgrade("farm")).ok)


func test_refuses_an_order_of_one_player() -> void:
	await client.sign_in()
	await other.client.sign_in()
	server.refuse_next_order("QUEUE_BUSY")

	assert_true((await client.upgrade("farm")).ok)
	assert_eq((await other.client.upgrade("farm")).reason, "QUEUE_BUSY")
	assert_true((await other.client.upgrade("farm")).ok)


func test_time_and_connection_are_the_same_for_everybody() -> void:
	await client.sign_in()
	await other.client.sign_in()
	server.skip(60)
	assert_eq(client.amount_of("food"), 160)
	assert_eq(other.client.amount_of("food"), 160)

	server.is_reachable = false
	assert_false(client.is_online())
	assert_false(other.client.is_online())
	server.is_reachable = true
	assert_true(client.is_online())
	assert_true(other.client.is_online())


func test_keeps_the_base_of_a_player_who_has_signed_out() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	var session := sessions.find_session("line")
	client.sign_out()
	await client.sign_in()
	assert_eq(client.builds().size(), 0)

	client.sign_out()
	sessions.save_session("line", session)
	await client.sign_in()
	assert_eq(client.builds()[0].building_id, "barracks")
