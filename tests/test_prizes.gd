extends "support/client_test.gd"
## The prizes that wait: asking, listening and collecting them, and what is read for that.

const ChangedPack := preload("support/changed_pack.gd")

const SECONDS_UNTIL_OLD := 30
const LIST := "/prizes"

var prizes: FourXPrizes
var claims: Array[FourXClaim]


func before_each() -> void:
	super()
	claims = []
	prizes = client.prizes
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_knows_nothing_until_the_server_has_answered() -> void:
	server.add_prize({"wood": 20})
	assert_eq([prizes.is_known(), prizes.waiting(), prizes.all()], [false, 0, []])
	assert_eq(line.sent, [], "a question sends nothing right away")
	clock.advance(0)
	assert_eq([prizes.is_known(), prizes.waiting(), prizes.all().size()], [true, 1, 1])
	client.sign_out()
	assert_eq([prizes.is_known(), prizes.waiting(), prizes.all()], [false, 0, []])
	assert_eq(prizes.time_to_claim(FourXPrize.new()), INF)
	assert_eq((await prizes.claim("any")).reason, FourXResult.NOT_SIGNED_IN)


func test_shows_the_newest_first_and_for_how_long() -> void:
	server.add_prize({"wood": 20})
	server.skip(5)
	server.add_prize({}, {"speed-up": 2}, 60, "season.won", {"league": "gold"})
	_bring_up_to_date()

	var newest := prizes.all()[0]
	assert_eq([newest.kind, newest.details], ["season.won", {"league": "gold"}])
	assert_eq([newest.reward.items, newest.won_ms], [{"speed-up": 2}, server._now_ms()])
	assert_eq(prizes.time_to_claim(newest), 60.0)
	assert_eq(prizes.time_to_claim(prizes.all()[1]), INF)
	assert_eq(prizes.all()[1].kind, FourXPrize.EVENT_PLACE)
	clock.advance(10)
	assert_eq(prizes.time_to_claim(newest), 50.0)


func test_what_a_game_gets_is_its_own() -> void:
	server.add_prize({"wood": 20}, {}, INF, "season.won", {"league": {"name": "gold"}})
	_look()
	var prize := prizes.all()[0]
	prize.reward.resources["wood"] = 1000
	prize.details.league.name = "lead"
	prize.overflow["wood"] = 5
	prize.expires_ms = 0

	prize = prizes.all()[0]
	assert_eq([prize.reward.resources, prize.overflow], [{"wood": 20}, {}])
	assert_eq([prize.details, prizes.waiting()], [{"league": {"name": "gold"}}, 1])


func test_a_new_prize_shows_while_somebody_asks() -> void:
	_look()
	var told: Array[int] = []
	prizes.changed.connect(func() -> void: told.append(prizes.waiting()))
	server.add_prize({"wood": 20})
	line.sent.clear()
	_play(SECONDS_UNTIL_OLD - 1, prizes.waiting)
	assert_eq([told, line.sent.size()], [[], 0], "not every few seconds")
	_play(2, prizes.waiting)
	assert_eq([told, line.sent.size()], [[1], 1])


func test_reads_nothing_for_a_game_that_never_asks() -> void:
	server.add_prize({"wood": 20})
	assert_true((await client.upgrade("hall")).ok)
	clock.advance(300)
	assert_eq(line.sent_to(LIST), [])


## Every answer with the base says how many there are.
func test_an_order_brings_the_news_of_a_prize() -> void:
	_look()
	server.add_prize({"wood": 20})
	assert_true((await client.upgrade("hall")).ok)
	line.sent.clear()
	_look()
	assert_eq([prizes.waiting(), line.sent.size()], [1, 1])


func test_an_order_that_brings_none_reads_none() -> void:
	server.add_prize({"wood": 20})
	server.add_prize({"wood": 20}, {}, 10)
	_look()
	line.sent.clear()
	assert_true((await client.upgrade("hall")).ok)
	_look()
	clock.advance(12)
	assert_true((await client.train("guard", 1)).reason != "", "it needs barracks")
	_look()
	assert_eq(prizes.waiting(), 1)
	assert_eq(line.sent_to(LIST), [], "the base counts the one that is over no more, either")


## The base is told of once more when the job ends, and it is from before the prizes.
func test_a_base_from_before_the_list_makes_nothing_old() -> void:
	server.add_build("hall", 5)
	_bring_up_to_date()
	server.add_prize({"wood": 20})
	prizes._keeper.outdate()
	_look()
	assert_eq(prizes.waiting(), 1)
	line.sent.clear()
	line.failing_path = sessions.find_session("line").base_id
	clock.advance(6)
	assert_has(news, "hall 2")
	_look()
	assert_eq(line.sent_to(LIST), [])


func test_a_prize_shows_after_a_sleep() -> void:
	_look()
	server.add_prize({"wood": 20})
	let_phone_sleep(3600)
	_look()
	assert_eq(prizes.waiting(), 1)


func test_a_prize_is_gone_at_its_end_without_a_connection() -> void:
	server.add_prize({"wood": 20}, {}, 10)
	_look()
	line.is_cut = true
	clock.advance(9.999)
	assert_eq([prizes.waiting(), prizes.all().size()], [1, 1])
	clock.advance(0.001)
	assert_eq([prizes.waiting(), prizes.all().size()], [0, 0])


## A crate fills one store, and a build makes room in another.
func test_what_does_not_fit_is_right_after_an_order() -> void:
	server.set_items("food-crate", 5)
	server.set_amount("food", 500)
	server.set_amount("wood", 1000)
	server.add_prize({"food": 400, "wood": 30, "gems": 9000})
	_bring_up_to_date()
	assert_eq(prizes.all()[0].overflow, {"wood": 30})
	line.sent.clear()
	assert_true((await client.use_item("food-crate")).ok)
	assert_eq(prizes.all()[0].overflow, {"food": 200, "wood": 30})
	assert_true((await client.upgrade("hall")).ok)
	assert_eq([client.amount_of("wood"), prizes.all()[0].overflow], [950, {"food": 200}])
	assert_eq(line.sent_to(LIST), [])


func test_claims_a_prize_and_everything_is_up_to_date() -> void:
	server.set_amount("wood", 990)
	var prize_id := server.add_prize({"wood": 50, "gems": 2}, {"speed-up": 1})
	_bring_up_to_date()
	assert_eq(prizes.all()[0].overflow, {"wood": 40})
	var claim := await prizes.claim(prize_id)

	assert_true(claim.ok)
	assert_eq(
		[claim.reward.resources, claim.reward.items], [{"wood": 10, "gems": 2}, {"speed-up": 1}]
	)
	assert_eq([client.amount_of("wood"), client.amount_of("gems")], [1000, 7])
	assert_eq([client.items_of("speed-up"), prizes.waiting(), prizes.all()], [1, 0, []])


## The list comes in before the base. By then the other prize doesn't fit any more.
func test_the_others_are_right_as_soon_as_one_is_gone() -> void:
	server.set_amount("wood", 600)
	var prize_id := server.add_prize({"wood": 300})
	server.add_prize({"wood": 300})
	_bring_up_to_date()
	assert_eq(prizes.all()[1].overflow, {})
	var told: Array[Dictionary] = []
	prizes.changed.connect(func() -> void: told.append(prizes.all()[0].overflow))
	assert_true((await prizes.claim(prize_id)).ok)
	assert_eq([told, prizes.all()[0].overflow], [[{"wood": 200}], {"wood": 200}])


## The farm makes 1 food a second, and the base is only read again when the store is full.
func test_what_does_not_fit_goes_along_with_a_store_that_fills_up() -> void:
	server.set_amount("food", 900)
	server.add_prize({"food": 300})
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(client.amount_of("food"), 900)
	clock.advance(20)
	_look()
	assert_eq(prizes.all()[0].overflow, {"food": 220})
	clock.advance(10)
	assert_eq(prizes.all()[0].overflow, {"food": 230})


## The store fills up here too, but it is far from full.
func test_nothing_is_said_to_be_lost_while_there_is_room() -> void:
	server.set_amount("food", 100)
	server.add_prize({"food": 100})
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	clock.advance(20)
	assert_eq([client.amount_of("food"), prizes.all()[0].overflow], [120, {}])


## The player has claimed it on another phone.
func test_an_order_brings_the_news_that_a_prize_is_gone() -> void:
	server.add_prize({"wood": 20})
	_look()
	server._prizes._won.values()[0][0].is_claimed = true
	assert_true((await client.upgrade("hall")).ok)
	_look()
	assert_eq(prizes.waiting(), 0)


func test_two_taps_claim_once() -> void:
	var prize_id := server.add_prize({"wood": 50})
	server.answer_delay_seconds = 0.1
	_start_claim(prize_id)
	_start_claim(prize_id)
	clock.advance(5)

	assert_eq(_reasons_of_claims(), ["", "PRIZE_ALREADY_CLAIMED"])
	assert_eq(client.amount_of("wood"), 350)


func test_a_lost_answer_claims_once() -> void:
	var prize_id := server.add_prize({"wood": 50})
	line.lost_answers = 2
	_start_claim(prize_id)
	clock.advance(10)

	assert_eq([_reasons_of_claims(), claims[0].reward.resources], [[""], {"wood": 50}])
	assert_eq([client.amount_of("wood"), prizes.waiting()], [350, 0])


## The claim ran, and nobody hears of it. What is true shows once the connection is back.
func test_a_claim_without_an_answer_shows_later() -> void:
	var prize_id := server.add_prize({"wood": 50})
	_look()
	line.lost_answers = 1000
	_start_claim(prize_id)
	clock.advance(40)
	assert_eq(_reasons_of_claims(), [FourXResult.NO_ANSWER])
	line.lost_answers = 0
	_play(20, prizes.waiting)
	assert_eq([client.amount_of("wood"), prizes.waiting()], [350, 0])


## Somebody has claimed it, and the list here doesn't know.
func test_a_refusal_brings_the_truth() -> void:
	var prize_id := server.add_prize({"wood": 50})
	_look()
	var held := prizes.all()[0]
	server._prizes._won.values()[0][0].is_claimed = true
	assert_eq([prizes.waiting(), prizes.all().size()], [1, 1])
	assert_eq((await prizes.claim(prize_id)).reason, "PRIZE_ALREADY_CLAIMED")
	assert_eq([prizes.waiting(), prizes.all()], [0, []])
	assert_eq(held.reward.resources, {"wood": 50})


## The clock of the server is a little ahead, so the end has come there and not here.
func test_a_claim_in_the_last_moment_comes_too_late() -> void:
	var prize_id := server.add_prize({"wood": 50}, {}, 10)
	_look()
	clock.advance(9.5)
	server._ahead_of_ticks_ms += 1000
	assert_eq(prizes.waiting(), 1)
	assert_eq((await prizes.claim(prize_id)).reason, "UNKNOWN_PRIZE")
	assert_eq([prizes.waiting(), prizes.all(), client.amount_of("wood")], [0, [], 300])


func test_the_id_goes_into_the_address_as_it_is() -> void:
	assert_eq((await prizes.claim("a/b?c")).reason, "BAD_REQUEST")
	assert_true(line.sent[0].path.ends_with("/prizes/a%2Fb%3Fc/claim"))


func test_a_new_pack_leaves_the_prizes_as_they_are() -> void:
	var player := FourXClient.new(server, FourXServerPack.new(PACK_FOLDER), null, clock)
	add_child_autofree(player)
	await player.sign_in()
	server.add_prize({"wood": 50})
	player.prizes.all()
	clock.advance(0)
	var known: Array[bool] = []
	player.pack_changed.connect(func() -> void: known.append(player.prizes.is_known()))
	var newer := ChangedPack.new(PACK_FOLDER)
	newer.raise_all_numbers()
	server.update_pack(newer)
	clock.advance(1)

	assert_eq([known, player.prizes.all()[0].reward.resources], [[true], {"wood": 50}])


## The player comes first in an event, and looks at the ranking and at nothing else that is read.
func test_a_final_ranking_shows_its_prize_within_half_a_minute() -> void:
	client.free()
	server = FourXFakeServer.new(FourXPackFolder.new("res://tests/content_with_prizes"), clock)
	line.switch_to(server)
	sessions = SessionMemory.new()
	client = FourXClient.new(
		line, FourXPackFolder.new("res://tests/content_with_prizes"), sessions, clock
	)
	add_child_autofree(client)
	await client.sign_in()
	var event_id := server.add_event("race")
	server.set_event_points(event_id, 5)
	_play(100 + 34, client.prizes.waiting)
	assert_eq(client.prizes.waiting(), 0)
	_play(1 + SECONDS_UNTIL_OLD + 1, client.prizes.waiting)

	assert_eq(client.prizes.waiting(), 1)
	assert_eq([client.prizes.all()[0].details.eventId], [event_id])


func _look() -> void:
	prizes.all()
	clock.advance(0)


func _bring_up_to_date() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()


## A screen that asks four times a second.
func _play(seconds: float, ask: Callable) -> void:
	for step: int in int(seconds * 4):
		ask.call()
		clock.advance(0.25)
	ask.call()


func _start_claim(prize_id: String) -> void:
	@warning_ignore("missing_await")
	_keep_claim(prize_id)


func _keep_claim(prize_id: String) -> void:
	claims.append(await prizes.claim(prize_id))


func _reasons_of_claims() -> Array:
	return claims.map(func(claim: FourXClaim) -> String: return claim.reason)
