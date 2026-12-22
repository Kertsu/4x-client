@abstract
extends "../support/player_test.gd"
## Everything a game can do, played from the first start on, with nothing but orders and time.
##
## The fake server and the real engine both play all of it, and have to answer the same down to the
## last number. `engine_answers.json` has what the engine answered. The fake is held to it, also
## where there is no engine to ask.

const Session := preload("res://addons/4x_client/session/session.gd")
const Transcript := preload("transcript.gd")
const Uuid := preload("res://addons/4x_client/shared/uuid.gd")

const ANSWERS_FILE := "res://tests/scenarios/engine_answers.json"

const SECONDS_PER_HOUR := 3600
const SECONDS_PER_DAY := 24 * SECONDS_PER_HOUR

## In real time. Only a server that has crashed takes this long.
const LONGEST_ANSWER_MS := 20_000

var server: FourXConnection
## One of every player.
var transcripts: Array[Transcript]
## Everybody's lines, the first player's too.
var lines: Array[Line]
var results: Array[FourXResult]


func before_each() -> void:
	super()
	server = start_server()
	transcripts = [Transcript.new(server)]
	line.switch_to(transcripts[0])
	lines = [line]
	results = []


func after_each() -> void:
	await until_answered()
	var scenario: String = gut.get_current_test_object().name
	compare_answers(scenario, Transcript.lines_of(transcripts))


func compare_answers(scenario: String, answers: Array[String]) -> void:
	var recorded: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ANSWERS_FILE))
	var expected: Array = recorded.get(scenario, [])
	assert_eq(answers.size(), expected.size(), "answers as often as the engine")

	for index: int in mini(answers.size(), expected.size()):
		if answers[index] != expected[index]:
			var answer := "\n%s\nand not like the engine\n%s" % [answers[index], expected[index]]
			fail_test("Answer %d is%s" % [index + 1, answer])
			return


## The server's time goes on while the phone sleeps.
@abstract func skip(seconds: float) -> void

@abstract func set_busy(is_busy: bool) -> void


func test_founds_a_base_and_continues_after_a_restart() -> void:
	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.amount_of("food"), 100)
	assert_eq(client.amount_of("gems"), 5)
	assert_eq(client.storage_of("gems"), INF)
	assert_eq(client.level_of("hall"), 1)
	assert_eq(client.level_of("barracks"), 0)

	await client.upgrade("barracks")
	await pass_time(7)
	restart()
	assert_eq(client.level_of("hall"), 0)

	result = await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.level_of("hall"), 1)
	assert_eq(client.amount_of("food"), 107)
	assert_eq(client.builds()[0].building_id, "barracks")
	assert_eq(client.time_left(client.builds()[0]), 8.0)


func test_starts_over_after_signing_out() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	client.sign_out()
	var result := await client.sign_in()

	assert_true(result.ok)
	assert_eq(client.builds(), [])
	assert_eq(client.amount_of("wood"), 300)


func test_refuses_a_player_it_does_not_know() -> void:
	var session := Session.new()
	session.refresh_token = "a token of another server"
	session.base_id = Uuid.random()
	sessions.save_session("line", session)

	var result := await client.sign_in()
	assert_eq(result.reason, "NOT_FOUND")


func test_refuses_a_base_it_does_not_know() -> void:
	await client.sign_in()
	var session := sessions.find_session("line")
	session.base_id = Uuid.random()
	sessions.save_session("line", session)
	restart()

	var result := await client.sign_in()
	assert_eq(result.reason, "NOT_FOUND")


## The answer to the founding never arrived, and since then the engine has forgotten its key.
func test_finds_a_base_that_was_founded_long_ago() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	var session := sessions.find_session("line")
	session.base_id = ""
	session.founding_key = Uuid.random()
	sessions.save_session("line", session)
	restart()

	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.builds()[0].building_id, "barracks")
	assert_ne(sessions.find_session("line").base_id, "")


func test_an_order_whose_token_has_run_out() -> void:
	await client.sign_in()
	await pass_time(1000)
	assert_eq(line.sent_to("/auth/refresh").size(), 1)
	await pass_time(890)
	var result := await client.upgrade("barracks")

	assert_true(result.ok)
	assert_eq(line.sent_to("/auth/refresh").size(), 2)
	assert_eq(line.sent_to("/builds").size(), 2)
	assert_eq(client.amount_of("wood"), 240)


func test_a_new_token_that_got_lost() -> void:
	await client.sign_in()
	restart()
	line.lost_answers = 1
	start(client.sign_in)
	await pass_time(1)
	assert_true(results[0].ok)
	assert_eq(line.sent_to("/auth/refresh").size(), 2)

	await pass_time(1000)
	assert_true((await client.upgrade("barracks")).ok)
	assert_eq(line.sent_to("/auth/sign-in").size(), 1)


## By then the server takes the token for a stolen one and ends the session.
func test_a_new_token_that_was_lost_for_too_long() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	restart()
	line.lost_answers = 1
	start(client.sign_in)
	await until_answered()
	line.is_cut = true
	await pass_time(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)

	line.is_cut = false
	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.level_of("barracks"), 1)
	assert_eq(ended, [])


func test_comes_back_after_months() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	restart()
	skip(61 * SECONDS_PER_DAY)

	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.level_of("barracks"), 1)


func test_stops_when_the_player_continues_on_another_phone() -> void:
	await client.sign_in()
	var other := make_other_phone()
	await other.sign_in()
	await other.upgrade("barracks")

	var result := await client.upgrade("farm")
	assert_eq(result.reason, "SESSION_REVOKED")
	await until_answered()
	assert_eq(ended, ["signed-in-elsewhere"])
	assert_false(client.is_signed_in())
	await pass_time(60)
	assert_true(other.is_signed_in())

	result = await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.level_of("barracks"), 1)
	result = await other.upgrade("farm")
	assert_eq(result.reason, "SESSION_REVOKED")


## Opening the game is the player's choice to play here.
func test_opens_on_this_phone_after_playing_on_another() -> void:
	await client.sign_in()
	var other := make_other_phone()
	await other.sign_in()
	await other.upgrade("barracks")
	restart()

	var result := await client.sign_in()
	assert_true(result.ok)
	assert_eq(client.builds()[0].building_id, "barracks")
	assert_eq(ended, [])


func test_amounts_count_up_to_the_storage_limit() -> void:
	await client.sign_in()
	await pass_time(60.5)
	assert_eq(client.amount_of("food"), 160)
	await pass_time(839.4)
	assert_eq(client.amount_of("food"), 999)

	await pass_time(3600)
	assert_eq(client.amount_of("food"), 1000)
	await client.upgrade("storehouse")
	assert_eq(client.amount_of("food"), 1000)

	await pass_time(20)
	assert_eq(client.storage_of("food"), 1500.0)
	assert_eq(client.amount_of("food"), 1010)


func test_a_building_stops_when_its_input_runs_out() -> void:
	await client.sign_in()
	await client.upgrade("sawmill")
	await pass_time(20)
	assert_eq(client.rate_of("wood"), -3600.0)
	assert_eq(client.rate_of("planks"), 1800.0)

	await pass_time(250)
	assert_eq(client.amount_of("wood"), 10)
	assert_eq(client.amount_of("planks"), 125)

	await pass_time(3600)
	assert_eq(client.amount_of("wood"), 0)
	assert_eq(client.amount_of("planks"), 130)
	assert_eq(client.rate_of("planks"), 0.0)


## The sawmill uses more than the woodcutter brings.
func test_a_building_that_gets_too_little_input() -> void:
	await client.sign_in()
	await client.upgrade("woodcutter")
	await client.upgrade("sawmill")
	await pass_time(60)
	assert_eq(client.rate_of("wood"), -2400.0)

	await pass_time(600)
	await client.upgrade("signpost")
	await pass_time(600)
	assert_gt(client.amount_of("planks"), 190)


func test_upgrades_a_building() -> void:
	await client.sign_in()
	var result := await client.upgrade("farm")
	assert_true(result.ok)
	assert_eq(client.amount_of("wood"), 280)
	assert_eq(client.builds()[0].level, 2)
	assert_eq(client.time_left(client.builds()[0]), 30.0)

	await pass_time(29.9)
	assert_eq(finished(), [])
	await pass_time(0.1)
	assert_eq(finished(), ["farm 2"])
	assert_eq(client.level_of("farm"), 2)
	assert_eq(client.rate_of("food"), 7200.0)

	await pass_time(10)
	assert_eq(client.amount_of("food"), 150)
	assert_eq(finished(), ["farm 2"])


func test_builds_two_at_once_and_more_with_a_better_hall() -> void:
	await client.sign_in()
	await client.upgrade("hall")
	await client.upgrade("storehouse")
	await _expect_refusal("upgrade", ["signpost"], "QUEUE_BUSY")

	await pass_time(10)
	assert_eq(finished().size(), 2)
	await client.upgrade("farm")
	await client.upgrade("storehouse")
	var third := await client.upgrade("woodcutter")
	assert_true(third.ok)
	assert_eq(client.builds().size(), 3)

	await pass_time(60)
	assert_eq(finished().slice(2), ["storehouse 2", "farm 2", "woodcutter 1"])


func test_a_build_that_takes_no_time() -> void:
	await client.sign_in()
	await client.upgrade("signpost")

	assert_eq(finished(), ["signpost 1"])
	assert_eq(client.level_of("signpost"), 1)
	assert_eq(client.builds(), [])


func test_trains_units() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	await pass_time(15)
	var result := await client.train("guard", 4)
	assert_true(result.ok)
	assert_eq(client.amount_of("food"), 75)
	assert_eq(client.time_left(client.trainings()[0]), 20.0)

	await pass_time(20)
	await client.train("guard", 2)
	await pass_time(10)
	assert_eq(finished(), ["barracks 1", "4 guard", "2 guard"])
	assert_eq(client.units_of("guard"), 6)


func test_researches_two_levels() -> void:
	await client.sign_in()
	var result := await client.research("logistics")
	assert_true(result.ok)
	assert_eq(client.amount_of("wood"), 270)
	assert_eq(client.researches()[0].level, 1)
	assert_eq(client.time_left(client.researches()[0]), 10.0)

	await pass_time(9.9)
	assert_eq(finished(), [])
	await pass_time(0.1)
	assert_eq(finished(), ["logistics 1"])
	assert_eq(client.research_level_of("logistics"), 1)

	await client.research("archery")
	await pass_time(60)
	await client.research("logistics")
	await pass_time(30)
	assert_eq(finished(), ["logistics 1", "archery 1", "logistics 2"])
	assert_eq(client.research_level_of("logistics"), 2)


## Only the level it has now gives queues, not the ones before it.
func test_research_lets_more_run_at_once() -> void:
	await client.sign_in()
	await client.research("logistics")
	await _expect_refusal("research", ["archery"], "RESEARCH_BUSY")
	await pass_time(10)
	await client.research("archery")
	await client.research("counting")
	assert_eq(client.researches().size(), 1)

	await pass_time(60)
	await client.research("logistics")
	await client.research("fletching")
	assert_eq(client.researches().size(), 2)
	await pass_time(30)
	await client.upgrade("farm")
	await client.upgrade("woodcutter")
	var third := await client.upgrade("storehouse")
	assert_true(third.ok)


func test_a_building_lets_more_research_run_at_once() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	await pass_time(10)
	await client.upgrade("storehouse")
	await pass_time(20)
	await client.research("archery")
	var second := await client.research("logistics")

	assert_true(second.ok)
	assert_eq(client.researches().size(), 2)


func test_research_that_takes_no_time() -> void:
	await client.sign_in()
	await client.research("counting")

	assert_eq(finished(), ["counting 1"])
	assert_eq(client.research_level_of("counting"), 1)
	assert_eq(client.researches(), [])


## Without a connection the client counts it as done by itself, and the engine agrees later.
func test_research_that_ended_meets_what_requires_it() -> void:
	await client.sign_in()
	await client.research("archery")
	await client.upgrade("barracks")
	await pass_time(30)
	assert_eq(client.missing_for_training("archer", 1).size(), 3)
	line.is_cut = true
	await pass_time(30)
	assert_eq(finished(), ["barracks 1", "archery 1"])
	assert_eq(reasons(client.missing_for_research("logistics")), [])
	assert_eq(
		reasons(client.missing_for_training("archer", 1)),
		["PREREQUISITE_NOT_MET", "INSUFFICIENT_ITEMS"]
	)

	line.is_cut = false
	await pass_time(15)
	await _expect_refusal("research", ["archery"], "INSUFFICIENT_ITEMS")
	await _expect_refusal("research", ["fletching"], "PREREQUISITE_NOT_MET")
	assert_eq(finished(), ["barracks 1", "archery 1"])


func test_refuses_upgrades_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _expect_refusal("upgrade", ["moon"], "UNKNOWN_BUILDING")
	await _expect_refusal("upgrade", ["monument"], "INSUFFICIENT_ITEMS")
	await client.upgrade("barracks")
	await _expect_refusal("upgrade", ["barracks"], "ALREADY_QUEUED")

	await client.upgrade("signpost")
	await _expect_refusal("upgrade", ["signpost"], "MAX_LEVEL_REACHED")
	await pass_time(15)
	await _expect_refusal("upgrade", ["barracks"], "PREREQUISITE_NOT_MET")

	# 240 wood left.
	await client.upgrade("hall")
	await client.upgrade("storehouse")
	await pass_time(10)
	await client.upgrade("storehouse")
	await client.upgrade("sawmill")
	await _expect_refusal("upgrade", ["barracks"], "INSUFFICIENT_RESOURCES")


func test_refuses_training_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _expect_refusal("train", ["dragon", 1], "UNKNOWN_UNIT")
	await _expect_refusal("train", ["guard", 1], "TRAINING_BUILDING_NOT_BUILT")
	await client.upgrade("barracks")
	await pass_time(15)
	await _expect_refusal("train", ["guard", 11], "TRAINING_CAPACITY_EXCEEDED")
	await _expect_refusal("train", ["archer", 1], "PREREQUISITE_NOT_MET")

	await client.train("guard", 10)
	await _expect_refusal("train", ["guard", 1], "TRAINING_BUSY")
	await pass_time(50)
	await _expect_refusal("train", ["guard", 10], "INSUFFICIENT_RESOURCES")


func test_refuses_research_for_the_reason_the_client_gives() -> void:
	await client.sign_in()
	await _expect_refusal("research", ["alchemy"], "UNKNOWN_RESEARCH")
	await _expect_refusal("research", ["fletching"], "PREREQUISITE_NOT_MET")
	await client.research("counting")
	await _expect_refusal("research", ["counting"], "MAX_LEVEL_REACHED")

	await client.research("logistics")
	await _expect_refusal("research", ["logistics"], "RESEARCH_BUSY")
	await pass_time(10)
	await client.research("archery")
	await _expect_refusal("research", ["archery"], "ALREADY_QUEUED")
	await pass_time(60)
	await _expect_refusal("research", ["archery"], "PREREQUISITE_NOT_MET")

	await client.upgrade("barracks")
	await pass_time(15)
	await client.train("guard", 10)
	await _expect_refusal("research", ["archery"], "INSUFFICIENT_RESOURCES")
	await pass_time(60)
	await _expect_refusal("research", ["archery"], "INSUFFICIENT_ITEMS")


func test_refuses_a_number_of_units_it_never_takes() -> void:
	await client.sign_in()
	for count: int in [0, -1, 10_001]:
		var result := await client.train("guard", count)
		assert_eq(result.reason, "BAD_REQUEST")
		await until_answered()


func test_an_order_whose_answer_got_lost_runs_once() -> void:
	await client.sign_in()
	line.lost_answers = 1
	start(client.upgrade.bind("barracks"))
	await pass_time(1)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/builds").size(), 2)
	assert_eq(client.builds().size(), 1)
	assert_eq(client.amount_of("wood"), 240)


## The order ran, its answer got lost, and the job is over when the order is sent again.
func test_a_job_that_was_over_before_its_order_was_answered() -> void:
	await client.sign_in()
	line.lost_answers = 4
	start(client.upgrade.bind("storehouse"))
	await pass_time(60)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/builds").size(), 5)
	assert_eq(finished(), ["storehouse 1"])


func test_research_that_was_over_before_its_order_was_answered() -> void:
	await client.sign_in()
	line.lost_answers = 4
	start(client.research.bind("logistics"))
	await pass_time(60)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/research").size(), 5)
	assert_eq(finished(), ["logistics 1"])
	assert_eq(client.research_level_of("logistics"), 1)


func test_plays_on_after_a_time_without_a_connection() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	line.is_cut = true
	await pass_time(20)
	assert_eq(finished(), ["storehouse 1"])
	assert_false(client.is_online())

	start(client.upgrade.bind("barracks"))
	await pass_time(40)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)

	line.is_cut = false
	await pass_time(15)
	assert_true(client.is_online())
	assert_eq(client.builds(), [])
	assert_eq(client.amount_of("wood"), 270)
	assert_eq(finished(), ["storehouse 1"])


func test_waits_for_a_busy_server() -> void:
	await client.sign_in()
	set_busy(true)
	start(client.upgrade.bind("barracks"))
	await pass_time(1.9)
	assert_eq(line.sent_to("/builds").size(), 1)
	assert_eq(results, [])

	set_busy(false)
	await pass_time(0.1)
	assert_eq(line.sent_to("/builds").size(), 2)
	assert_true(results[0].ok)
	assert_true(client.is_online())


func test_a_phone_that_slept_while_jobs_ended() -> void:
	await client.sign_in()
	await client.upgrade("farm")
	await client.upgrade("sawmill")
	await pass_time(5)
	clock.sleep(100)
	skip(100)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()

	assert_eq(finished(), ["sawmill 1", "farm 2"])
	# 30 s at 1 food a second and 75 s at 2.
	assert_eq(client.amount_of("food"), 280)
	assert_eq(client.amount_of("planks"), 42)
	await pass_time(60)
	assert_eq(finished().size(), 2)


func test_a_phone_that_slept_while_research_ended() -> void:
	await client.sign_in()
	await client.research("logistics")
	await client.upgrade("farm")
	await pass_time(5)
	clock.sleep(100)
	skip(100)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()

	assert_eq(finished(), ["logistics 1", "farm 2"])
	assert_eq(client.research_level_of("logistics"), 1)
	await pass_time(60)
	assert_eq(finished().size(), 2)


func test_opens_crates() -> void:
	await _start_with_items()
	assert_eq(client.items_of("food-crate"), 5)
	var result := await client.use_item("food-crate")
	assert_true(result.ok)
	assert_eq(client.amount_of("food"), 450)
	assert_eq(client.amount_of("planks"), 12)

	# The half of a plank from the first one counts too. 350 food finds no room.
	await client.use_item("food-crate", 3)
	assert_eq(client.items_of("food-crate"), 1)
	assert_eq(client.amount_of("food"), 1000)
	assert_eq(client.amount_of("planks"), 50)

	await pass_time(60)
	await client.use_item("food-crate")
	assert_eq(client.items_of("food-crate"), 0)
	assert_eq(client.amount_of("food"), 1000)
	assert_eq(client.amount_of("planks"), 62)


func test_speeds_up_a_build() -> void:
	await _start_with_items()
	await client.upgrade("farm")
	var build := client.builds()[0]
	await pass_time(3.5)
	assert_true((await client.use_item("speed-up", 2, build)).ok)
	assert_eq(client.time_left(build), 18.5)
	assert_true((await client.use_item("build-speed-up", 1, build)).ok)
	assert_eq(client.time_left(build), 8.5)

	await pass_time(8.4)
	assert_eq(finished(), [])
	await pass_time(0.1)
	assert_eq(finished(), ["farm 2"])
	await pass_time(60)
	assert_eq(finished(), ["farm 2"])
	# 12 s at 1 food a second and 60 s at 2.
	assert_eq(client.amount_of("food"), 282)


func test_speeds_up_research() -> void:
	await _start_with_items()
	await client.research("logistics")
	var research := client.researches()[0]
	await _expect_refusal("use_item", ["build-speed-up", 1, research], "INVALID_TARGET")
	assert_true((await client.use_item("speed-up", 1, research)).ok)
	assert_eq(client.time_left(research), 6.0)

	line.lost_answers = 1
	start(client.use_item.bind("speed-up", 2, research))
	await pass_time(1)
	assert_true(results[0].ok)
	assert_eq(finished(), ["logistics 1"])
	assert_eq(client.items_of("speed-up"), 2)
	await _expect_refusal("use_item", ["speed-up", 1, research], "INVALID_TARGET")

	# The level is there at once, with its second queue.
	await client.research("archery")
	await _expect_refusal("research", ["logistics"], "PREREQUISITE_NOT_MET")
	await client.use_item("speed-up", 2, client.researches()[0])
	await pass_time(51.9)
	assert_eq(finished(), ["logistics 1"])
	await pass_time(0.1)
	assert_eq(finished(), ["logistics 1", "archery 1"])
	await pass_time(60)
	assert_eq(finished().size(), 2)


func test_ends_jobs_at_once_with_more_than_they_need() -> void:
	await _start_with_items()
	await client.upgrade("barracks")
	await client.upgrade("farm")
	await client.use_item("speed-up", 5, client.builds()[0])
	assert_eq(finished(), ["barracks 1"])
	assert_eq(client.items_of("speed-up"), 0)
	assert_eq(client.time_left(client.builds()[0]), 30.0)

	await client.train("guard", 4)
	await client.use_item("training-speed-up", 2, client.trainings()[0])
	assert_eq(finished(), ["barracks 1", "4 guard"])
	assert_eq(client.units_of("guard"), 4)
	await client.use_item("build-speed-up", 3, client.builds()[0])
	assert_eq(finished(), ["barracks 1", "4 guard", "farm 2"])
	assert_eq(client.rate_of("food"), 7200.0)

	await pass_time(60)
	assert_eq(finished().size(), 3)


func test_refuses_items_for_the_reason_the_client_gives() -> void:
	await _start_with_items()
	await _expect_refusal("use_item", ["food-crate", 0], "BAD_REQUEST")
	await _expect_refusal("use_item", ["food-crate", 10_001], "BAD_REQUEST")
	await _expect_refusal("use_item", ["wand", 10_001], "BAD_REQUEST")
	await _expect_refusal("use_item", ["wand", 1], "UNKNOWN_ITEM")
	await _expect_refusal("use_item", ["wand/of ice", 1], "UNKNOWN_ITEM")
	await _expect_refusal("use_item", ["food-crate", 6], "INSUFFICIENT_ITEMS")
	await _expect_refusal("use_item", ["permit", 1], "INSUFFICIENT_ITEMS")
	await _expect_refusal("use_item", ["speed-up", 6], "INSUFFICIENT_ITEMS")
	await _expect_refusal("use_item", ["speed-up", 1], "INVALID_TARGET")

	await client.upgrade("barracks")
	var build := client.builds()[0]
	await _expect_refusal("use_item", ["training-speed-up", 1, build], "INVALID_TARGET")
	await pass_time(15)
	await _expect_refusal("use_item", ["speed-up", 1, build], "INVALID_TARGET")
	assert_eq(client.items_of("speed-up"), 5)
	assert_eq(client.items_of("training-speed-up"), 5)
	assert_eq(client.items_of("food-crate"), 5)


## The phone slept and hasn't heard yet that the job is over.
func test_a_speed_up_for_a_job_that_has_just_ended_is_not_spent() -> void:
	await _start_with_items()
	await client.upgrade("storehouse")
	skip(10)
	var build := client.builds()[0]
	assert_eq(reasons(client.missing_for_item("speed-up", 1, build)), [])

	var result := await client.use_item("speed-up", 1, build)
	assert_eq(result.reason, "INVALID_TARGET")
	await until_answered()
	assert_eq(client.items_of("speed-up"), 5)
	assert_eq(finished(), ["storehouse 1"])


func test_a_speed_up_whose_answer_got_lost_is_spent_once() -> void:
	await _start_with_items()
	await client.upgrade("farm")
	await client.upgrade("storehouse")
	line.lost_answers = 1
	start(client.use_item.bind("speed-up", 2, client.builds()[0]))
	await pass_time(1)
	assert_true(results[0].ok)
	assert_eq(client.items_of("speed-up"), 3)
	assert_eq(client.time_left(client.builds()[0]), 21.0)

	line.lost_answers = 1
	start(client.use_item.bind("build-speed-up", 1, client.builds()[1]))
	await pass_time(1)
	assert_true(results[1].ok)
	assert_eq(line.sent_to("/use").size(), 4)
	assert_eq(client.items_of("build-speed-up"), 4)
	assert_eq(finished(), ["storehouse 1"])
	await pass_time(60)
	assert_eq(finished(), ["storehouse 1", "farm 2"])


func test_gives_a_reward_for_every_day_in_a_row() -> void:
	await client.sign_in()
	await _expect_daily_reward(0, true, {"food": 50})
	var claim := await client.daily_reward.claim()
	assert_eq(claim.reward.resources, {"food": 50})
	assert_eq(client.amount_of("food"), 150)
	await _expect_daily_reward(1, false, {"wood": 200, "gems": 1})

	claim = await client.daily_reward.claim()
	assert_eq(claim.reason, "ALREADY_SIGNED_IN")

	# The game starts at midnight and its day at 4.
	await pass_time(4 * SECONDS_PER_HOUR - 1)
	await _expect_daily_reward(1, false, {"wood": 200, "gems": 1})
	await pass_time(1)
	await _expect_daily_reward(1, true, {"wood": 200, "gems": 1})
	claim = await client.daily_reward.claim()
	assert_eq(claim.reward.resources, {"wood": 200, "gems": 1})
	assert_eq(claim.reward.items, {"permit": 2})
	assert_eq(client.items_of("permit"), 2)
	assert_eq(client.items_of("food-crate"), 5)
	assert_eq(client.amount_of("gems"), 6)

	# The third day only has VIP points, and then the ladder starts over.
	await sleep_days(1)
	await _expect_daily_reward(2, true, {})
	claim = await client.daily_reward.claim()
	assert_true(claim.ok)
	assert_eq(claim.reward.resources, {})
	await _expect_daily_reward(3, false, {"food": 50})


func test_a_missed_day_keeps_the_streak_and_two_end_it() -> void:
	await client.sign_in()
	await client.daily_reward.claim()
	await sleep_days(2)
	await _expect_daily_reward(1, true, {"wood": 200, "gems": 1})
	await client.daily_reward.claim()
	await _expect_daily_reward(2, false, {})

	await sleep_days(3)
	await _expect_daily_reward(0, true, {"food": 50})
	await client.daily_reward.claim()
	await _expect_daily_reward(1, false, {"wood": 200, "gems": 1})


func test_a_daily_reward_for_a_store_that_is_almost_full() -> void:
	await client.sign_in()
	await pass_time(874.5)
	var claim := await client.daily_reward.claim()

	# There was room for 25.5.
	assert_eq(claim.reward.resources, {"food": 25})
	assert_eq(client.amount_of("food"), 1000)


func test_a_claim_whose_answer_got_lost_runs_once() -> void:
	await client.sign_in()
	line.lost_answers = 1
	start(client.daily_reward.claim)
	await pass_time(1)

	var claim: FourXClaim = results[0]
	assert_true(claim.ok)
	assert_eq(claim.reward.resources, {"food": 50})
	assert_eq(client.amount_of("food"), 151)
	assert_eq(client.daily_reward.streak(), 1)


## The answer comes the next day. It is still about the day before.
func test_a_claim_that_is_answered_on_the_next_day() -> void:
	await client.sign_in()
	await pass_time(4 * SECONDS_PER_HOUR - 1)
	await _expect_daily_reward(0, true, {"food": 50})
	line.lost_answers = 2
	start(client.daily_reward.claim)
	await pass_time(3)

	var claim: FourXClaim = results[0]
	assert_true(claim.ok)
	await _expect_daily_reward(1, true, {"wood": 200, "gems": 1})


## A phone that knows the player's secret, and nothing else of them.
func make_other_phone() -> FourXClient:
	var session := sessions.find_session("line")
	session.refresh_token = ""

	var on_this_phone := sessions
	sessions = SessionMemory.new()
	sessions.save_session("line", session)
	var other := make_client()
	sessions = on_this_phone
	return other


## Signs in to a base with items in it, from the first daily reward.
func _start_with_items() -> void:
	await client.sign_in()
	assert_true((await client.daily_reward.claim()).ok)


## Starts an order without waiting for its result, which will be in `results`.
func start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


## Lets time pass. What an alarm on the way asks the server is answered before time goes on.
func pass_time(seconds: float) -> void:
	var end_ms := clock.ticks_ms() + roundi(seconds * HandClock.MS_PER_SECOND)
	await until_answered()
	while clock.ring_next_alarm(end_ms):
		if is_anybody_waiting():
			await until_answered()
	clock.advance(float(end_ms - clock.ticks_ms()) / HandClock.MS_PER_SECOND)


## The player comes back after `count` days.
func sleep_days(count: int) -> void:
	clock.sleep(count * SECONDS_PER_DAY)
	skip(count * SECONDS_PER_DAY)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()


func until_answered() -> void:
	# A result comes while the client is still at work, so let it go on first.
	await get_tree().process_frame
	var give_up_ms := Time.get_ticks_msec() + LONGEST_ANSWER_MS
	while is_anybody_waiting() and Time.get_ticks_msec() < give_up_ms:
		await get_tree().process_frame
	assert_false(is_anybody_waiting(), "the server answers")


## Whether the server still has something to answer to anybody.
func is_anybody_waiting() -> bool:
	return lines.any(func(each: Line) -> bool: return each.is_waiting())


## The server refuses for the first thing that the client said was missing.
func _expect_refusal(order: String, arguments: Array, reason: String) -> void:
	var missing: Array[FourXMissing] = client.callv("missing_for_" + _noun_of(order), arguments)
	var result: FourXResult = await client.callv(order, arguments)

	assert_eq(result.reason, reason)
	assert_eq(reasons(missing)[0], reason)
	await until_answered()


## Asks like a screen that comes into view: once, and again when there is an answer.
func _expect_daily_reward(streak: int, is_waiting: bool, resources: Dictionary) -> void:
	client.daily_reward.is_known()
	await pass_time(0)

	assert_true(client.daily_reward.is_known())
	assert_eq(client.daily_reward.streak(), streak)
	assert_eq(client.daily_reward.is_waiting(), is_waiting)
	assert_eq(client.daily_reward.next_reward().resources, resources)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _noun_of(order: String) -> String:
	var nouns := {"train": "training", "use_item": "item"}
	return nouns.get(order, order)
