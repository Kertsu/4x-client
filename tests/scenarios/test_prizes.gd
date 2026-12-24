extends "scenario_test.gd"
## What a place in a final ranking wins, and collecting it. They play with a pack of their own, in
## which a daily reward is worth 10 points in every event.
##
## On the engine, a ranking is only final after every job that began before the end is counted. So
## no scenario here leaves one that isn't saved.

const Uuid := preload("res://addons/4x_client/shared/uuid.gd")

const NEWER_PACK := "res://tests/content_with_prizes_next"

const SECONDS_IN_EVENT := 100
## How long the engine waits after a ranking is due.
const FREEZE_DELAY := 35
const SECONDS_UNTIL_READ_AGAIN := 30
const MOST_SHOWN := 50


func pack_folder() -> String:
	return "res://tests/content_with_prizes"


## The place decides: the first, the second and the third win something, and the fourth nothing.
func test_a_place_in_a_ranking_wins_a_prize() -> void:
	await client.sign_in()
	var others: Array[OtherPlayer] = [join(), join(), join()]
	for other: OtherPlayer in others:
		await other.client.sign_in()
	await add_event("race", 0)
	for player: FourXClient in (
		[client, others[0].client, others[1].client, others[2].client] as Array[FourXClient]
	):
		assert_true((await player.daily_reward.claim()).ok)
		await pass_time(1)
	await _look()
	assert_eq([client.prizes.is_known(), client.prizes.waiting()], [true, 0])
	await _finish_event()

	var prize := client.prizes.all()[0]
	assert_eq(prize.kind, FourXPrize.EVENT_PLACE)
	assert_eq(
		[prize.details.templateId, prize.details.rank, prize.details.points], ["race", 1.0, 10.0]
	)
	assert_eq(
		[prize.reward.resources, prize.reward.items], [{"food": 450, "gems": 3}, {"trophy": 1}]
	)
	assert_eq(client.prizes.time_to_claim(prize), float(SECONDS_PER_DAY))
	assert_eq(client.prizes.waiting(), 1)
	for index: int in others.size():
		await _look(others[index].client)
	assert_eq([others[0].client.prizes.all()[0].details.rank], [2.0])
	assert_eq(others[1].client.prizes.all()[0].reward.resources, {"food": 20})
	assert_eq(others[2].client.prizes.all(), [])


func test_what_does_not_fit_is_lost() -> void:
	await _win("race")
	assert_eq(client.amount_of("food"), 101)
	assert_eq(client.prizes.all()[0].overflow, {"food": 51})
	var claim := await client.prizes.claim(client.prizes.all()[0].id)

	assert_true(claim.ok)
	assert_eq(
		[claim.reward.resources, claim.reward.items], [{"food": 399, "gems": 3}, {"trophy": 1}]
	)
	assert_eq([client.amount_of("food"), client.amount_of("gems")], [500, 8])
	assert_eq([client.items_of("trophy"), client.prizes.waiting()], [1, 0])
	# Nothing else tells of it, or counts it.
	client.reports.all()
	await pass_time(0)
	assert_eq(client.reports.all().size(), 1)
	assert_eq(client.reports.all()[0].kind, FourXReport.DAILY_REWARD)


func test_a_player_makes_room_first() -> void:
	await _win("race")
	assert_true((await client.upgrade("hall")).ok)
	assert_eq(client.prizes.all()[0].overflow, {}, "without another look at the prizes")
	await pass_time(SECONDS_UNTIL_READ_AGAIN)
	await _look()
	assert_eq(client.prizes.all()[0].overflow, {})
	var claim := await client.prizes.claim(client.prizes.all()[0].id)
	assert_eq(claim.reward.resources, {"food": 450, "gems": 3})
	assert_eq(client.amount_of("food"), 491)


## The farm fills the store up in the meantime. The client says the same as the server.
func test_the_room_gets_less_by_the_clock() -> void:
	await _win("race")
	assert_true((await client.upgrade("farm")).ok)
	await pass_time(10)
	await _look()
	assert_eq(client.prizes.all()[0].overflow, {"food": 51})
	await pass_time(20)
	assert_eq(client.prizes.all()[0].overflow, {"food": 61})
	var claim := await client.prizes.claim(client.prizes.all()[0].id)
	assert_eq(claim.reward.resources, {"food": 389, "gems": 3})


func test_refuses_what_can_not_be_claimed() -> void:
	await client.sign_in()
	var ada := join()
	await ada.client.sign_in()
	await add_event("race", 0)
	await client.daily_reward.claim()
	await pass_time(1)
	await ada.client.daily_reward.claim()
	await _finish_event()
	await _look(ada.client)
	var prize_id := client.prizes.all()[0].id

	assert_eq((await ada.client.prizes.claim(prize_id)).reason, "UNKNOWN_PRIZE")
	assert_true((await client.prizes.claim(prize_id)).ok)
	assert_eq((await client.prizes.claim(prize_id)).reason, "PRIZE_ALREADY_CLAIMED")
	assert_eq((await client.prizes.claim(Uuid.random())).reason, "UNKNOWN_PRIZE")
	assert_eq((await client.prizes.claim("first")).reason, "BAD_REQUEST")
	assert_eq((await client.prizes.claim("")).reason, "BAD_REQUEST")
	assert_eq(client.amount_of("food"), 500)


func test_a_lost_answer_claims_once() -> void:
	await _win("race")
	line.lost_answers = 1
	start(func() -> FourXResult: return await client.prizes.claim(client.prizes.all()[0].id))
	await pass_time(5)

	assert_true(results[0].ok)
	assert_eq([client.amount_of("gems"), client.items_of("trophy")], [8, 1])
	assert_eq(client.prizes.waiting(), 0)


func test_a_prize_is_gone_at_its_end() -> void:
	await _win("race")
	var prize := client.prizes.all()[0]
	skip(SECONDS_PER_DAY - 1)
	clock.sleep(SECONDS_PER_DAY - 1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _look()
	assert_eq([client.prizes.waiting(), client.prizes.time_to_claim(prize)], [1, 1.0])
	await pass_time(1)
	assert_eq([client.prizes.waiting(), client.prizes.all()], [0, []])

	assert_eq((await client.prizes.claim(prize.id)).reason, "UNKNOWN_PRIZE")
	assert_eq(client.items_of("trophy"), 0)


func test_a_prize_without_an_end_waits() -> void:
	await _win("keepsake")
	assert_eq(client.prizes.time_to_claim(client.prizes.all()[0]), INF)
	await sleep_days(100)
	await run_maintenance()
	restart()
	await client.sign_in()
	await _look()
	assert_eq(client.prizes.waiting(), 1)
	assert_eq((await client.prizes.claim(client.prizes.all()[0].id)).reward.items, {"trophy": 2})


## The rules of an event are those from when somebody first had points in it. Nobody has any in the
## second one before the new pack.
func test_a_new_pack_changes_no_prize() -> void:
	await client.sign_in()
	await add_event("race", 0)
	await add_event("keepsake", 50)
	assert_true((await client.daily_reward.claim()).ok)
	await pass_time(60)
	await update_pack(NEWER_PACK)
	var ada := join()
	await ada.client.sign_in()
	assert_true((await ada.client.daily_reward.claim()).ok)
	await pass_time(SECONDS_IN_EVENT + FREEZE_DELAY - 60)
	await run_maintenance()
	await _look()
	await _look(ada.client)
	assert_eq(client.prizes.all()[0].reward.resources, {"food": 450, "gems": 3})
	assert_eq(ada.client.prizes.all()[0].reward.resources, {"food": 20})
	assert_eq(client.prizes.time_to_claim(client.prizes.all()[0]), float(SECONDS_PER_DAY))

	await pass_time(50)
	await run_maintenance()
	await _look(ada.client)
	assert_eq(ada.client.prizes.waiting(), 2)
	assert_eq(ada.client.prizes.all()[0].reward.items, {"trophy": 9})
	assert_eq(client.prizes.waiting(), 1)


## All these events run at once, and one daily reward scores in each. The server shows 50 prizes,
## and the next one moves up.
func test_more_prizes_than_the_server_shows() -> void:
	await client.sign_in()
	for index: int in MOST_SHOWN + 1:
		await add_event("keepsake", index / 1000.0)
	await pass_time(1)
	assert_true((await client.daily_reward.claim()).ok)
	await _finish_event()
	assert_eq([client.prizes.waiting(), client.prizes.all().size()], [MOST_SHOWN + 1, MOST_SHOWN])

	assert_true((await client.prizes.claim(client.prizes.all()[0].id)).ok)
	assert_eq([client.prizes.waiting(), client.prizes.all().size()], [MOST_SHOWN, MOST_SHOWN])
	assert_true((await client.prizes.claim(client.prizes.all()[-1].id)).ok)
	assert_eq(client.prizes.waiting(), MOST_SHOWN - 1)


## The player is the first in an event of this kind, and has looked at the prize.
func _win(template_id: String) -> void:
	await client.sign_in()
	await add_event(template_id, 0)
	assert_true((await client.daily_reward.claim()).ok)
	await _finish_event()
	assert_eq(client.prizes.waiting(), 1)


## Waits until the ranking of an event that began by now is final.
func _finish_event() -> void:
	await pass_time(SECONDS_IN_EVENT + FREEZE_DELAY)
	await run_maintenance()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await _look()


func _look(player: FourXClient = client) -> void:
	player.prizes.all()
	await pass_time(0)
