extends "scenario_test.gd"
## What ranks and titles pay. They play with the pack that has some. Never let two seats of a player
## begin at the same moment: the engine sorts what they pay by ids that are random.

const HERALD_SECONDS := 60
const QUARTERMASTER_SECONDS := 90
const OFFICER_SECONDS := 3600

var ada: OtherPlayer


func pack_folder() -> String:
	return "res://tests/content_with_ranks"


func test_a_title_pays_after_every_whole_interval() -> void:
	await _start()
	await _give(client.alliance.set_title, "herald")
	await pass_time(HERALD_SECONDS - 1.001)
	assert_eq(await _paid(), [])
	assert_true(ada.client.alliance.are_rewards_known())
	await pass_time(0.001)
	assert_eq(await _paid(), ["herald"])
	await pass_time(HERALD_SECONDS)
	assert_eq(await _paid(), ["herald", "herald"])

	await _expect_claim({"food": 2}, {})
	assert_eq(ada.client.amount_of("food"), 102)
	assert_eq(ada.client.alliance.rewards(), [])
	# Nothing is left, and that is no refusal.
	await _expect_claim({}, {})
	await pass_time(HERALD_SECONDS)
	assert_eq(await _paid(), ["herald"])


func test_a_rank_and_a_title_pay_side_by_side() -> void:
	await _start()
	await _give(client.alliance.set_rank, "officer")
	await _give(client.alliance.set_title, "quartermaster")
	await pass_time(OFFICER_SECONDS)
	var paid := await _paid()
	assert_eq(paid.size(), 41)
	# The rank is one second older than the title.
	assert_eq(paid.find("officer"), 39)
	await _expect_claim({"food": 90}, {"permit": 40})
	assert_eq(ada.client.items_of("permit"), 40)


func test_another_seat_starts_anew() -> void:
	await _start()
	await _give(client.alliance.set_rank, "elder")
	await _give(client.alliance.set_title, "herald")
	await pass_time(HERALD_SECONDS - 10)
	# The same one goes on, and so it does with another rank.
	await _give(client.alliance.set_title, "herald")
	await _give(client.alliance.set_rank, "officer")
	await pass_time(8)
	assert_eq(await _paid(), ["herald"])

	await pass_time(50)
	await _give(client.alliance.set_title, "quartermaster")
	await pass_time(QUARTERMASTER_SECONDS - 2)
	assert_eq(await _paid(), ["herald"])
	await _give(client.alliance.set_title, "herald")
	await pass_time(HERALD_SECONDS)
	assert_eq(await _paid(), ["herald", "herald"])
	# Without any title, nothing more comes.
	await _give(client.alliance.set_title, "")
	await pass_time(HERALD_SECONDS * 2)
	assert_eq(await _paid(), ["herald", "herald"])
	await _expect_claim({"food": 2}, {})


func test_what_was_earned_stays_after_leaving() -> void:
	await _start()
	await _give(client.alliance.set_title, "herald")
	await pass_time(HERALD_SECONDS)
	assert_true((await ada.client.alliance.leave()).ok)
	await pass_time(HERALD_SECONDS)
	assert_eq(await _paid(), ["herald"])
	assert_null(ada.client.alliance.mine())

	# With the next time in it, the title has to be given again.
	await _let_in_ada()
	await pass_time(HERALD_SECONDS)
	assert_eq(await _paid(), ["herald"])
	await _expect_claim({"food": 1}, {})


func test_what_was_earned_stays_for_who_was_sent_away() -> void:
	await _start()
	await _give(client.alliance.set_title, "herald")
	# To the moment of the payout, which counts.
	await pass_time(HERALD_SECONDS - 1)
	assert_true((await client.alliance.kick(_id_of(ada))).ok)
	await pass_time(HERALD_SECONDS)
	assert_eq(await _paid(), ["herald"])
	await _expect_claim({"food": 1}, {})


func test_what_was_earned_stays_when_the_alliance_ends() -> void:
	await _start()
	await _give(client.alliance.set_title, "herald")
	await pass_time(HERALD_SECONDS * 2)
	assert_true((await client.alliance.disband()).ok)
	await pass_time(HERALD_SECONDS)
	assert_eq(await _paid(), ["herald", "herald"])
	await _expect_claim({"food": 2}, {})


## The leader has no seat, and the old one gets that of the new one.
func test_handing_over_the_lead_ends_and_starts_a_seat() -> void:
	await _start()
	await _give(client.alliance.set_rank, "officer")
	await _give(client.alliance.set_title, "herald")
	await pass_time(OFFICER_SECONDS)
	assert_true((await ada.client.alliance.claim_rewards()).ok)
	assert_true((await client.alliance.hand_over_to(_id_of(ada))).ok)
	await pass_time(OFFICER_SECONDS - 1)
	assert_eq(await _paid(), [])
	assert_eq(await _paid(client), [])
	await pass_time(1)
	assert_eq(await _paid(), [])
	assert_eq(await _paid(client), ["officer"])


## Nobody gives the lead, and all the same the next leader has no seat any more.
func test_the_next_leader_is_paid_no_longer() -> void:
	await _start()
	await _give(client.alliance.set_rank, "officer")
	await _give(client.alliance.set_title, "herald")
	await pass_time(HERALD_SECONDS)
	assert_true((await client.alliance.leave()).ok)
	await pass_time(OFFICER_SECONDS)
	assert_eq(await _paid(), ["herald"])
	await _expect_claim({"food": 1}, {})
	assert_eq(ada.client.alliance.mine().leader_id, _id_of(ada))


## After a day the first is gone, and there are more than fit into one answer.
func test_payouts_run_out() -> void:
	await _start()
	await _give(client.alliance.set_title, "herald")
	await pass_time(HERALD_SECONDS - 1)
	var first := await _first_paid()
	assert_eq(ada.client.alliance.time_to_claim(first), float(SECONDS_PER_DAY))
	await pass_time(SECONDS_PER_DAY - 0.001)
	assert_eq((await _first_paid()).earned_ms, first.earned_ms)
	assert_eq(ada.client.alliance.rewards().size(), 50)
	await pass_time(0.001)
	assert_eq((await _first_paid()).earned_ms, first.earned_ms + HERALD_SECONDS * 1000)

	# There is room for 400 of the 1440 that wait, and the rest is lost.
	await _expect_claim({"food": 400}, {})
	assert_eq(ada.client.alliance.rewards(), [])
	await pass_time(HERALD_SECONDS)
	await _expect_claim({"food": 0}, {})


func test_no_lost_answer_claims_twice() -> void:
	await _start()
	await _give(client.alliance.set_title, "herald")
	await pass_time(HERALD_SECONDS * 2)
	ada.line.lost_answers = 2
	start(ada.client.alliance.claim_rewards)
	await pass_time(10)
	var claim: FourXClaim = results[-1]
	assert_eq([claim.ok, claim.reward.resources], [true, {"food": 2}])
	assert_eq(ada.client.amount_of("food"), 102)


## Two players on the server. The first one leads an alliance with the other in it.
func _start() -> void:
	await client.sign_in()
	ada = join()
	await ada.client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	await pass_time(1)
	await _let_in_ada()


## As a novice, who gets nothing.
func _let_in_ada() -> void:
	await let_into_alliance(ada, client)
	await pass_time(1)


## Gives Ada a rank or a title, and lets a second pass.
func _give(order: Callable, id: String) -> void:
	var result: FourXResult = await order.call(_id_of(ada), id)
	assert_true(result.ok, result.reason)
	await pass_time(1)


## The ranks and titles that have paid, by their ids, once for every payout.
func _paid(player: FourXClient = ada.client) -> Array:
	await _look(player)
	return player.alliance.rewards().map(
		func(payout: FourXAllianceReward) -> String: return payout.rank_id + payout.title_id
	)


func _first_paid() -> FourXAllianceReward:
	await _look(ada.client)
	return ada.client.alliance.rewards()[0]


## Reads it whatever the client knows, like after a sleep.
func _look(player: FourXClient) -> void:
	player.notification(NOTIFICATION_APPLICATION_RESUMED)
	player.alliance.rewards()
	await pass_time(0)


func _expect_claim(resources: Dictionary, items: Dictionary) -> void:
	var claim := await ada.client.alliance.claim_rewards()
	assert_true(claim.ok, claim.reason)
	assert_eq([claim.reward.resources, claim.reward.items], [resources, items])


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
