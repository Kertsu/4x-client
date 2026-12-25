extends "scenario_test.gd"
## An id in capital letters is still the same one, in every order that takes one from the game.
## Ranks and titles are in `test_ranks.gd`.

var other: OtherPlayer


func test_in_orders_about_an_alliance() -> void:
	await client.sign_in()
	other = join()
	await other.client.sign_in()
	var other_id := other.sessions.find_session("line").base_id.to_upper()
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	var hall := client.alliance.mine().id
	assert_true((await other.client.alliance.look_up(hall.to_upper())).ok)
	assert_true((await other.client.alliance.ask_to_join(hall.to_upper())).ok)
	assert_eq(other.client.alliance.asked(), hall)
	assert_true((await client.alliance.reject(other_id)).ok)
	assert_true((await other.client.alliance.ask_to_join(hall)).ok)
	# Members of the same moment are in the order of their ids, which are random.
	await pass_time(1)
	assert_true((await client.alliance.approve(other_id)).ok)

	assert_true((await client.alliance.hand_over_to(other_id)).ok)
	assert_eq(client.alliance.mine().leader_id, other_id.to_lower())
	var own_id := sessions.find_session("line").base_id
	assert_true((await other.client.alliance.kick(own_id.to_upper())).ok)
	assert_eq(other.client.alliance.mine().members.size(), 1)


## The report of a newcomer has an id, and the one of a daily reward has words and a day in its id.
func test_in_the_inbox() -> void:
	await client.sign_in()
	other = join()
	await other.client.sign_in()
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	# Members of the same moment are in the order of their ids, which are random.
	await pass_time(1)
	await let_into_alliance(other, client)
	await pass_time(1)
	assert_true((await client.daily_reward.claim()).ok)
	client.reports.all()
	await pass_time(0)
	var ids := client.reports.all().map(
		func(report: FourXReport) -> String: return report.id.to_upper()
	)
	assert_eq(ids.size(), 2)
	for id: String in ids:
		assert_true((await client.reports.mark_read(id)).ok)
	await pass_time(0)

	assert_eq(client.reports.all().map(_is_read), [false, true])


func test_in_a_claim_of_an_event() -> void:
	await client.sign_in()
	await add_event("busy-hands", 0)
	assert_true((await client.upgrade("storehouse")).ok)
	await pass_time(10)
	client.events.all()
	await pass_time(0)
	var event_id := client.events.all()[0].id
	assert_eq((await client.events.claim(event_id.to_upper(), 0)).reward.resources, {"wood": 50})

	assert_eq((await client.events.claim(event_id, 0)).reason, "ALREADY_CLAIMED")


func _is_read(report: FourXReport) -> bool:
	return report.is_read
