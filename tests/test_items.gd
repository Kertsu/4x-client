extends "support/client_test.gd"
## Using items: what is spent, what a speed-up does to a job, and what is told about it.

const PackInMemory := preload("support/pack_in_memory.gd")

var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	server.set_level("barracks", 1)
	for item_id: String in ["food-crate", "speed-up", "build-speed-up", "training-speed-up"]:
		server.set_items(item_id, 5)
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_shows_every_item_of_the_pack() -> void:
	assert_eq(
		client.item_ids(),
		[
			"permit",
			"food-crate",
			"speed-up",
			"build-speed-up",
			"training-speed-up",
			"builder",
			"foreman",
			"shield",
			"war-drum",
			"herald",
			"plain-picture",
			"laurel-frame",
			"name-tag",
			"medal",
			"lucky-box",
		]
	)
	assert_eq(client.items_of("food-crate"), 5)
	assert_eq(client.items_of("builder"), 0)
	assert_eq(client.find_item("food-crate").resources, {"food": 300.0, "planks": 12.5})
	assert_eq(client.find_item("speed-up").seconds, 4)
	assert_null(client.find_item("wand"))


func test_a_crate_gives_what_is_in_it() -> void:
	var result := await client.use_item("food-crate")

	assert_true(result.ok)
	assert_eq(client.amount_of("food"), 400)
	assert_eq(client.amount_of("planks"), 12)
	assert_eq(client.items_of("food-crate"), 4)
	assert_eq(news, ["changed"])


func test_uses_several_at_once() -> void:
	await client.use_item("food-crate", 2)

	assert_eq(client.amount_of("food"), 700)
	assert_eq(client.amount_of("planks"), 25)
	assert_eq(client.items_of("food-crate"), 3)


func test_spends_every_crate_also_when_the_store_is_full() -> void:
	await client.use_item("food-crate", 4)
	assert_eq(client.amount_of("food"), 1000)
	assert_eq(client.items_of("food-crate"), 1)

	server.set_amount("food", 1200)
	await client.use_item("food-crate")
	assert_eq(client.amount_of("food"), 1200)
	assert_eq(client.items_of("food-crate"), 0)


func test_a_full_store_is_noticed_after_a_crate() -> void:
	await client.use_item("food-crate", 2)
	clock.advance(300)

	assert_eq(client.amount_of("food"), 1000)
	assert_eq(line.reads(), 1)


func test_a_speed_up_brings_the_end_of_a_job_forward() -> void:
	await client.upgrade("farm")
	var build := client.builds()[0]
	news.clear()
	var result := await client.use_item("speed-up", 2, build)

	assert_true(result.ok)
	assert_eq(client.items_of("speed-up"), 3)
	assert_eq(client.time_left(client.builds()[0]), 22.0)
	assert_eq(client.time_left(build), 22.0, "also for the job it was given")
	assert_eq(news, ["changed"])

	clock.advance(21.9)
	assert_eq(finished(), [])
	clock.advance(0.1)
	assert_eq(finished(), ["farm 2"])
	assert_eq(client.rate_of("food"), 7200.0)
	clock.advance(60)
	assert_eq(finished(), ["farm 2"])


func test_a_speed_up_can_end_a_job_at_once() -> void:
	await client.train("guard", 3)
	var training := client.trainings()[0]
	var left: Array[float] = []
	client.training_finished.connect(
		func(done: FourXTraining) -> void: left.append(client.time_left(done))
	)
	news.clear()
	await client.use_item("training-speed-up", 2, training)

	assert_eq(news, ["changed", "3 guard"])
	assert_eq(left, [0.0])
	assert_eq(client.units_of("guard"), 3)
	assert_eq(client.trainings(), [])
	assert_eq(client.time_left(training), 0.0)
	assert_eq(client.items_of("training-speed-up"), 3)

	clock.advance(60)
	assert_eq(finished(), ["3 guard"])
	assert_eq(client.units_of("guard"), 3)


func test_speeds_up_research_and_tells_it_once() -> void:
	await client.research("archery")
	var research := client.researches()[0]
	assert_eq(_missing("speed-up", 1, research), [])
	assert_eq(_missing("build-speed-up", 1, research), ["INVALID_TARGET"])
	await client.use_item("speed-up", 2, research)
	assert_eq(client.time_left(research), 52.0)
	clock.advance(45)
	assert_eq(finished(), [])

	news.clear()
	await client.use_item("speed-up", 2, research)
	assert_eq(news, ["changed", "archery 1"])
	assert_eq(client.research_level_of("archery"), 1)
	assert_eq(client.researches(), [])
	clock.advance(60)
	assert_eq(finished(), ["archery 1"])


func test_a_speed_up_leaves_other_jobs_alone() -> void:
	await client.upgrade("farm")
	await client.upgrade("storehouse")
	await client.train("guard", 3)
	await client.use_item("build-speed-up", 1, client.builds()[1])

	assert_eq(finished(), ["storehouse 1"])
	assert_eq(client.time_left(client.builds()[0]), 30.0)
	assert_eq(client.time_left(client.trainings()[0]), 15.0)


func test_a_job_that_a_speed_up_ended_is_told_once_when_the_answer_got_lost() -> void:
	await client.upgrade("farm")
	line.lost_answers = 1
	_use("build-speed-up", 3, client.builds()[0])
	assert_eq(finished(), [])
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq(finished(), ["farm 2"])
	assert_eq(client.items_of("build-speed-up"), 2)
	var sent := line.sent_to("/use")
	assert_eq(sent.size(), 2)
	assert_eq(sent[0].key, sent[1].key)

	clock.advance(60)
	assert_eq(finished(), ["farm 2"])


## By the clock of the client the job ends while the order is still on its way.
func test_a_job_is_told_once_when_it_ends_while_the_answer_is_lost() -> void:
	await client.upgrade("storehouse")
	line.lost_answers = 4
	_use("speed-up", 1, client.builds()[0])
	clock.advance(60)

	assert_true(results[0].ok)
	assert_eq(line.sent_to("/use").size(), 5)
	assert_eq(finished(), ["storehouse 1"])
	assert_eq(client.items_of("speed-up"), 4)


func test_a_job_that_was_sped_up_runs_on_after_a_lost_answer() -> void:
	await client.upgrade("farm")
	line.lost_answers = 1
	_use("build-speed-up", 1, client.builds()[0])
	clock.advance(1)
	assert_eq(client.time_left(client.builds()[0]), 19.0)
	assert_eq(client.items_of("build-speed-up"), 4)

	clock.advance(19)
	assert_eq(finished(), ["farm 2"])
	clock.advance(60)
	assert_eq(finished(), ["farm 2"])


func test_a_speed_up_that_ran_without_an_answer_shows_up_later() -> void:
	await client.upgrade("woodcutter")
	line.lost_answers = 1
	_use("build-speed-up", 5, client.builds()[0])
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(client.items_of("build-speed-up"), 5)

	line.is_cut = false
	clock.advance(15)
	assert_eq(client.items_of("build-speed-up"), 0)
	assert_eq(finished(), ["woodcutter 1"])
	clock.advance(60)
	assert_eq(finished(), ["woodcutter 1"])


func test_a_speed_up_for_a_job_that_has_just_ended_is_not_spent() -> void:
	await client.upgrade("storehouse")
	var build := client.builds()[0]
	assert_eq(_missing("speed-up", 1, build), [])
	line.is_cut = true
	clock.advance(10)
	assert_eq(_missing("speed-up", 1, build), ["INVALID_TARGET"])

	line.is_cut = false
	var result := await client.use_item("speed-up", 1, build)
	assert_eq(result.reason, "INVALID_TARGET")
	assert_eq(client.items_of("speed-up"), 5)
	assert_eq(finished(), ["storehouse 1"])


## The server is ahead, because the phone slept. The client doesn't know that the job has ended.
func test_a_job_that_ended_on_the_server_first_is_told_once() -> void:
	await client.upgrade("storehouse")
	server.skip(60)
	var build := client.builds()[0]
	assert_eq(_missing("speed-up", 1, build), [])

	var result := await client.use_item("speed-up", 1, build)
	assert_eq(result.reason, "INVALID_TARGET")
	assert_eq(client.items_of("speed-up"), 5)
	assert_eq(finished(), ["storehouse 1"])


## A job that takes no time is told without the id it had.
func test_a_job_without_an_id_is_no_target() -> void:
	var told: Array[FourXBuild] = []
	client.build_finished.connect(func(build: FourXBuild) -> void: told.append(build))
	line.lost_answers = 4
	@warning_ignore("missing_await")
	client.upgrade("storehouse")
	clock.advance(60)
	assert_eq(told[0].id, "")

	var result := await client.use_item("speed-up", 1, told[0])
	assert_eq(result.reason, "INVALID_TARGET")
	assert_eq(_missing("speed-up", 1, told[0]), ["INVALID_TARGET"])
	# The engine takes an empty id for a mistake and says BAD_REQUEST.
	var body: Dictionary = line.sent_to("/use")[0].body
	assert_eq(body, {"count": 1})


## The pack is from a newer engine than this version of the add-on.
func test_does_not_send_an_item_it_can_not_use() -> void:
	var wand := {"id": "wand", "effect": {"type": "magic"}}
	var pack := PackInMemory.new({"resources": [], "buildings": [], "items": [wand]})
	client.free()
	client = FourXClient.new(line, pack, sessions, clock)
	add_child_autofree(client)
	server.set_items("wand", 2)
	await client.sign_in()
	line.sent.clear()
	var result := await client.use_item("wand")

	assert_eq(result.reason, FourXResult.ITEM_NOT_SUPPORTED)
	assert_ne(result.message, "")
	assert_eq(_missing("wand"), [FourXResult.ITEM_NOT_SUPPORTED])
	assert_eq(client.items_of("wand"), 2)
	assert_eq(line.sent.size(), 0)


func test_an_id_with_a_slash_stays_one_item() -> void:
	var result := await client.use_item("wand/of ice")

	assert_eq(result.reason, "UNKNOWN_ITEM")
	assert_string_ends_with(line.sent[0].path, "/items/wand%2Fof%20ice/use")


func test_two_taps_are_two_uses() -> void:
	_use("food-crate", 1)
	_use("food-crate", 1)

	assert_eq(client.items_of("food-crate"), 3)
	var sent := line.sent_to("/use")
	assert_ne(sent[0].key, sent[1].key)


func test_needs_a_player() -> void:
	client.sign_out()

	assert_eq(client.items_of("food-crate"), 0)
	assert_eq(_missing("food-crate"), [FourXResult.NOT_SIGNED_IN])
	assert_eq((await client.use_item("food-crate")).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq((await client.use_item("lucky-box")).reason, FourXResult.NOT_SIGNED_IN)


func test_a_pack_without_items_has_none() -> void:
	var pack := PackInMemory.new({"resources": [], "buildings": []})
	var made := FourXClient.new(FourXFakeServer.new(pack, clock), pack, SessionMemory.new(), clock)
	add_child_autofree(made)

	assert_true((await made.sign_in()).ok)
	assert_eq(made.item_ids(), [])
	assert_eq((await made.use_item("food-crate")).reason, "UNKNOWN_ITEM")


func _use(item_id: String, count: int, job: FourXJob = null) -> void:
	@warning_ignore("missing_await")
	_keep_result(client.use_item.bind(item_id, count, job))


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _missing(item_id: String, count: int = 1, job: FourXJob = null) -> Array[String]:
	return reasons(client.missing_for_item(item_id, count, job))
