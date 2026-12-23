extends "support/client_test.gd"
## Quests: asking, claiming and listening, and being right after everything else a game does.

const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const SECONDS_PER_DAY := 24 * 3600

## The tests start at midnight on a Thursday, the pack's day at 4 and its week on Saturday.
const SECONDS_TO_NEXT_DAY := 4 * 3600
const SECONDS_TO_NEXT_WEEK := 2 * SECONDS_PER_DAY + SECONDS_TO_NEXT_DAY

var quests: FourXQuests
var claims: Array[FourXClaim]


func before_each() -> void:
	super()
	claims = []
	quests = client.quests
	quests.changed.connect(_note.bind("quests"))
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_knows_nothing_until_the_server_has_answered() -> void:
	assert_false(quests.is_known())
	assert_eq(quests.all(), [])
	assert_eq(quests.waiting(), 0)

	clock.advance(0)
	assert_eq(news, ["quests"])
	assert_eq(
		_ids(),
		[
			"drill",
			"settle-in",
			"onward",
			"homestead",
			"chest",
			"works",
			"hunt",
			"introduce",
			"spender",
		]
	)


func test_says_what_a_quest_is_like() -> void:
	_look()
	var drill := _quest("drill")
	assert_eq(drill.reset, FourXQuest.DAILY)
	assert_eq(quests.time_left(drill), float(SECONDS_TO_NEXT_DAY))
	assert_true(drill.is_locked)
	assert_eq([drill.waits_for, drill.missing.size()], ["settle-in", 0])
	assert_eq([drill.steps[1].progress, drill.steps[1].goal], [0, 9])
	assert_eq(drill.steps[1].reward.resources, {"gems": 2, "food": 400})

	var works := _quest("works")
	assert_eq(works.reset, FourXQuest.WEEKLY)
	assert_eq(quests.time_left(works), float(SECONDS_TO_NEXT_WEEK))
	assert_true(works.is_locked)
	assert_eq(works.waits_for, "")
	assert_eq(works.missing[0].any_of[0].id, "storehouse")

	var settle_in := _quest("settle-in")
	assert_eq(settle_in.reset, FourXQuest.NEVER)
	assert_eq(quests.time_left(settle_in), INF)
	assert_false(settle_in.is_locked)
	assert_eq([settle_in.steps[1].progress, settle_in.steps[1].goal], [0, 2])
	assert_eq(settle_in.steps[1].missing[1].any_of.size(), 2)


func test_the_time_left_of_a_quest_from_before_goes_on() -> void:
	_look()
	var drill := _quest("drill")
	clock.advance(SECONDS_TO_NEXT_DAY - 1)
	assert_eq(quests.time_left(drill), 1.0)
	clock.advance(2)
	assert_eq(quests.time_left(drill), 0.0)
	client.sign_out()
	assert_eq(quests.time_left(drill), 0.0)


func test_what_a_game_does_with_the_list_changes_nothing() -> void:
	_look()
	quests.all().clear()

	assert_eq(quests.all().size(), 9)


func test_sends_nothing_while_nobody_asks() -> void:
	server.add_build("storehouse", 5)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(10)
	await client.upgrade("farm")
	clock.advance(3 * SECONDS_PER_DAY)

	assert_eq(_reads(), 0)


func test_shows_a_build_that_has_ended() -> void:
	await client.upgrade("storehouse")
	_show_for(9.75)
	assert_eq(quests.waiting(), 0)
	_show_for(0.5)

	assert_eq(quests.waiting(), 1)
	assert_true(_quest("settle-in").steps[0].is_waiting)
	assert_false(_quest("works").is_locked)
	assert_eq(_quest("works").steps[0].progress, 1)


## A screen that is told of the build asks right then.
func test_a_question_from_the_news_about_a_build_leads_to_the_right_answer() -> void:
	_look()
	client.build_finished.connect(func(_build: FourXBuild) -> void: quests.waiting())
	await client.upgrade("storehouse")
	clock.advance(11)

	assert_eq(quests.waiting(), 1)


func test_shows_a_build_that_a_speed_up_ended() -> void:
	server.set_items("speed-up", 5)
	await client.upgrade("storehouse")
	_look()
	await client.use_item("speed-up", 3, client.builds()[0])
	_look()

	assert_true(_quest("settle-in").steps[0].is_waiting)
	assert_eq(_quest("works").steps[0].progress, 1)
	assert_eq(_quest("works").steps[1].progress, 3)


func test_shows_training_and_research_that_have_ended() -> void:
	await _open_the_drill()
	server.add_training("guard", 5, 3)
	server.add_research("logistics", 4)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_show_for(3.5)
	assert_eq(_quest("drill").steps[0].progress, 5)
	assert_eq(_quest("drill").steps[1].progress, 6)
	assert_eq(_quest("works").steps[2].progress, 0)

	_show_for(1)
	assert_eq(_quest("works").steps[2].progress, 5)
	assert_true(_quest("works").steps[3].is_waiting)


func test_shows_an_item_that_was_used() -> void:
	server.set_level("storehouse", 1)
	server.set_items("speed-up", 5)
	await client.upgrade("farm")
	_look()
	await client.use_item("speed-up", 2, client.builds()[0])
	_look()

	assert_eq(_quest("works").steps[1].progress, 2)


func test_shows_that_the_daily_reward_was_claimed() -> void:
	await _open_the_drill()
	server.set_streak(1)
	_look()
	assert_eq(_quest("onward").steps[1].progress, 0)
	await client.daily_reward.claim()
	_look()

	assert_true(_quest("onward").steps[1].is_waiting)


## It may have run all the same.
func test_reads_again_after_an_order_without_an_answer() -> void:
	server.set_level("storehouse", 1)
	server.set_items("speed-up", 5)
	# It takes a minute, so it doesn't end in the meantime.
	await client.upgrade("woodcutter")
	_look()
	line.lost_answers = 1
	_start(client.use_item.bind("speed-up", 2, client.builds()[0]))
	line.is_cut = true
	_show_for(31)
	line.is_cut = false
	_show_for(16)

	assert_eq(_quest("works").steps[1].progress, 2)


func test_reads_again_after_a_daily_reward_without_an_answer() -> void:
	await _open_the_drill()
	server.set_streak(1)
	_look()
	line.lost_answers = 1
	_start(client.daily_reward.claim)
	line.is_cut = true
	_show_for(31)
	line.is_cut = false
	_show_for(16)

	assert_true(_quest("onward").steps[1].is_waiting)


## The base comes from a server whose clock is right, and the quests from one that is behind.
func test_shows_a_build_soon_after_a_server_that_is_behind_did_not_count_it() -> void:
	await client.upgrade("storehouse")
	clock.advance(10)
	assert_eq(client.level_of("storehouse"), 1)
	server._ahead_of_ticks_ms -= 300
	_look()
	server._ahead_of_ticks_ms += 300
	assert_eq(quests.waiting(), 0)
	_show_for(5.5)

	assert_eq(quests.waiting(), 1)


## What a screen shows first is its own choice.
func test_a_step_knows_its_number() -> void:
	_look()
	for quest: FourXQuest in quests.all():
		for index: int in quest.steps.size():
			assert_eq(quest.steps[index].index, index)


func test_claims_a_step() -> void:
	server.set_level("storehouse", 1)
	server.set_amount("planks", 495)
	var claim := await quests.claim("settle-in", 0)

	assert_true(claim.ok)
	assert_eq(claim.reason, "")
	assert_eq(claim.reward.resources, {"planks": 5})
	assert_eq(line.sent[0].path.get_slice("/", 3), "quests")
	var body: Dictionary = line.sent[0].body
	assert_eq(body, {"step": 0})


## The store has room for a hair less than 110, and only whole amounts count.
func test_does_not_round_up_what_a_store_took() -> void:
	await _open_the_drill()
	server.set_quest_points("drill", 1, 9)
	server.set_amount("food", client.storage_of("food") - 110 + 2e-13)
	var claim := await quests.claim("drill", 1)

	assert_eq(claim.reward.resources, {"gems": 2, "food": 109})


func test_everything_is_up_to_date_when_the_claim_gives_its_result() -> void:
	server.set_level("storehouse", 1)
	server.set_level("barracks", 1)
	await quests.claim("settle-in", 0)
	_look()
	assert_eq(quests.waiting(), 1)
	assert_true(_quest("drill").is_locked)
	line.sent.clear()
	line.seconds_back = 1
	_claim("settle-in", 1)
	clock.advance(2.9)
	assert_eq(claims, [])

	clock.advance(0.1)
	assert_eq(claims[0].reward.items, {"food-crate": 1})
	assert_eq(client.items_of("food-crate"), 1)
	assert_true(_quest("settle-in").steps[1].is_claimed)
	assert_false(_quest("drill").is_locked)
	assert_eq(_quest("chest").steps[0].progress, 5)
	assert_true(_quest("onward").steps[0].is_waiting)
	assert_eq(line.sent.size(), 3)
	clock.advance(5)
	assert_eq(line.sent.size(), 3)


func test_two_taps_claim_once() -> void:
	server.set_level("storehouse", 1)
	server.answer_delay_seconds = 1
	_claim("settle-in", 0)
	_claim("settle-in", 0)
	clock.advance(20)

	assert_true(claims[0].ok)
	assert_eq(claims[1].reason, "ALREADY_CLAIMED")
	assert_eq(claims[1].reward.resources, {})
	assert_eq(client.amount_of("planks"), 20)


func test_a_claim_whose_answer_got_lost_still_says_what_the_player_got() -> void:
	server.set_level("storehouse", 1)
	line.lost_answers = 1
	_claim("settle-in", 0)
	assert_eq(claims, [])
	clock.advance(1)

	assert_true(claims[0].ok)
	assert_eq(claims[0].reward.resources, {"planks": 20})
	assert_eq(client.amount_of("planks"), 20)
	assert_true(_quest("settle-in").steps[0].is_claimed)


func test_says_why_a_claim_is_refused() -> void:
	assert_eq((await quests.claim("wand", 0)).reason, "UNKNOWN_QUEST")
	assert_eq((await quests.claim("wand/of ice", 0)).reason, "UNKNOWN_QUEST")
	assert_eq((await quests.claim("chest", 1)).reason, "UNKNOWN_STEP")
	assert_eq((await quests.claim("chest", -1)).reason, "BAD_REQUEST")
	assert_eq((await quests.claim("chest", 0)).reason, "STEP_NOT_REACHED")
	assert_eq((await quests.claim("drill", 0)).reason, "QUEST_LOCKED")

	client.sign_out()
	assert_eq((await quests.claim("chest", 0)).reason, FourXResult.NOT_SIGNED_IN)


func test_a_new_day_starts_while_the_game_is_open() -> void:
	server.set_quest_points("chest", 0, 10)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(SECONDS_TO_NEXT_DAY - 1)
	_look()
	assert_eq(quests.waiting(), 1)
	assert_eq(client.amount_of("gems"), 5)
	_show_for(1.5)

	assert_eq(quests.waiting(), 0)
	assert_eq(_quest("chest").steps[0].progress, 0)
	assert_eq(quests.time_left(_quest("chest")), SECONDS_PER_DAY - 0.5)
	assert_eq(client.amount_of("gems"), 10)


## A screen that shows only the base has it too.
func test_the_base_has_what_the_server_paid_without_a_question_about_quests() -> void:
	server.set_quest_points("chest", 0, 10)
	clock.advance(60)
	news.clear()
	clock.advance(SECONDS_TO_NEXT_DAY - 61)
	assert_eq(client.amount_of("gems"), 5)
	clock.advance(1)

	assert_eq(client.amount_of("gems"), 10)
	assert_has(news, "changed")


func test_a_new_day_starts_while_the_phone_sleeps() -> void:
	server.set_quest_points("chest", 0, 10)
	_look()
	let_phone_sleep(SECONDS_PER_DAY)
	_show_for(6)

	assert_eq(quests.waiting(), 0)
	assert_eq(client.amount_of("gems"), 10)


func test_a_new_week_starts() -> void:
	server.set_level("storehouse", 1)
	server.set_quest_points("works", 0, 2)
	clock.advance(SECONDS_TO_NEXT_WEEK - 1)
	_look()
	assert_eq(quests.waiting(), 2)
	assert_eq(client.amount_of("gems"), 5)
	_show_for(1.5)

	assert_eq(client.amount_of("gems"), 15)
	assert_eq(_quest("works").steps[0].progress, 0)


func test_the_base_is_not_read_at_a_new_day_without_quests_that_start_over() -> void:
	await _play_with([{"id": "once", "reset": "none", "steps": [_counts_builds(1)]}])
	line.sent.clear()
	clock.advance(3 * SECONDS_PER_DAY)
	assert_eq(line.sent.size(), 0)

	await _play_with([{"id": "daily", "reset": "daily", "steps": [_counts_builds(1)]}])
	news.clear()
	clock.advance(3 * SECONDS_PER_DAY)
	assert_eq(news.count("changed"), 3)


func test_does_not_ask_all_the_time_while_a_server_is_still_in_the_day_before() -> void:
	server.fill_storage()
	clock.advance(3600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(SECONDS_TO_NEXT_DAY - 3601)
	_look()
	server._ahead_of_ticks_ms -= 20_000
	_show_for(1)
	line.sent.clear()
	_show_for(40)

	assert_eq(quests.time_left(_quest("chest")), SECONDS_PER_DAY - 20.0)
	assert_lt(_reads(), 7)


func test_a_pack_without_quests_has_none() -> void:
	await _play_with(null)
	_look()

	assert_true(quests.is_known())
	assert_eq(quests.all(), [])
	assert_eq((await quests.claim("chest", 0)).reason, "UNKNOWN_QUEST")


## The game and the server aren't updated at the same moment.
func test_a_server_with_other_quests_than_the_game() -> void:
	var once := {"id": "new one", "reset": "none", "steps": [_counts_builds(0)]}
	await _play_with([once], false)
	_look()
	assert_eq(_ids(), ["new one"])
	assert_eq(quests.waiting(), 1)

	var claim := await quests.claim("new one", 0)
	assert_true(claim.ok)
	assert_eq((await quests.claim("chest", 0)).reason, "UNKNOWN_QUEST")


func test_knows_nothing_of_the_player_before() -> void:
	_look()
	client.sign_out()
	assert_false(quests.is_known())
	assert_eq(quests.all(), [])


## Signs in on a server whose pack has these quests, or none. The game has the same pack, or that of
## the other tests.
func _play_with(list: Variant, has_game_them: bool = true) -> void:
	var kinds := {
		"resources": [{"id": "food", "defaultStorage": 100}],
		"buildings": [{"id": "hall", "levels": [{"buildSeconds": 1}]}],
	}
	if list != null:
		kinds["quests"] = {"quests": list}
	var pack := PackInMemory.new(kinds)
	client.sign_out()
	server = FourXFakeServer.new(pack, clock)
	line.switch_to(server)
	if has_game_them:
		client.free()
		client = FourXClient.new(line, pack, sessions, clock)
		client.base_changed.connect(_note.bind("changed"))
		add_child_autofree(client)
		quests = client.quests
	await client.sign_in()


func _counts_builds(target: int) -> Dictionary:
	return {
		"count": {"on": "building.upgraded", "points": 1},
		"target": target,
		"reward": {"resources": {"food": 5}},
	}


func _open_the_drill() -> void:
	server.set_level("storehouse", 1)
	server.set_level("barracks", 1)
	await quests.claim("settle-in", 0)
	await quests.claim("settle-in", 1)


func _start(call_it: Callable) -> void:
	@warning_ignore("missing_await")
	call_it.call()


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	quests.is_known()
	clock.advance(0)


## Asks four times a second, like a screen that is shown.
func _show_for(seconds: float) -> void:
	quests.waiting()
	for quarter: int in int(seconds * 4):
		clock.advance(0.25)
		quests.waiting()


func _claim(quest_id: String, step: int) -> void:
	@warning_ignore("missing_await")
	_keep_claim(quest_id, step)


func _keep_claim(quest_id: String, step: int) -> void:
	claims.append(await quests.claim(quest_id, step))


func _quest(quest_id: String) -> FourXQuest:
	for quest: FourXQuest in quests.all():
		if quest.id == quest_id:
			return quest

	return null


func _ids() -> Array[String]:
	var ids: Array[String] = []
	for quest: FourXQuest in quests.all():
		ids.append(quest.id)
	return ids


## Reads of the quests.
func _reads() -> int:
	return line.sent_to("/quests").size()
