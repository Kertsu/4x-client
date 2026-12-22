extends GutTest

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const BaseKeeper := preload("res://addons/4x_client/base/base_keeper.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Courier := preload("res://addons/4x_client/connection/courier.gd")
const HandClock := preload("res://tests/support/hand_clock.gd")
const ScriptedConnection := preload("res://tests/support/scripted_connection.gd")

var clock: HandClock
var connection: ScriptedConnection
var keeper: BaseKeeper
## The jobs it told, by id.
var told: Array[String]


func before_each() -> void:
	clock = HandClock.new()
	connection = ScriptedConnection.new()
	keeper = BaseKeeper.new(Courier.new(connection, clock), clock)
	told = []
	keeper.job_finished.connect(_note)


## Both orders are for three guards. The first still trains, so the second one is what has ended.
func test_does_not_take_an_earlier_job_for_the_one_just_ordered() -> void:
	var earlier := BaseViews.training("earlier", "guard", 3, 600)
	keeper.adopt(_answer({"trainingQueue": [earlier]}))
	keeper.adopt(_answer({"trainingQueue": [earlier]}), FourXTraining.new("ordered", 0, "guard", 3))

	assert_eq(told, ["ordered"])


func test_does_not_take_a_job_of_another_size_for_the_one_just_ordered() -> void:
	var other := BaseViews.training("other", "guard", 5, 600)
	keeper.adopt(_answer({}))
	keeper.adopt(_answer({"trainingQueue": [other]}), FourXTraining.new("ordered", 0, "guard", 3))

	assert_eq(told, ["ordered"])


func test_tells_a_job_that_a_speed_up_ended_and_when_that_was() -> void:
	var build := BaseViews.build("build", "hall", 2, 600)
	keeper.adopt(_answer({"buildQueue": [build]}))
	var ends: Array[int] = []
	keeper.job_finished.connect(func(job: FourXJob) -> void: ends.append(job.ends_ms))
	keeper.adopt(_answer({}))
	keeper.adopt(_answer({}))

	assert_eq(told, ["build"])
	assert_eq(ends, [BaseViews.AS_OF_MS], "it doesn't end in the future")


func test_tells_a_job_that_was_sped_up_once_at_its_new_end() -> void:
	keeper.adopt(_answer({"buildQueue": [BaseViews.build("build", "hall", 2, 600)]}))
	keeper.adopt(_answer({"buildQueue": [BaseViews.build("build", "hall", 2, 3)]}))
	clock.advance(2.9)
	assert_eq(told, [])

	clock.advance(0.1)
	assert_eq(told, ["build"])
	clock.advance(600)
	assert_eq(told, ["build"])


## One had ended by itself while nobody was listening, and the speed-up ended the other after it.
func test_tells_jobs_in_the_order_they_ended_also_when_one_was_sped_up() -> void:
	var sped_up := BaseViews.build("sped up", "hall", 2, 600)
	var ended := BaseViews.training("ended", "guard", 3, 20)
	keeper.adopt(_answer({"buildQueue": [sped_up], "trainingQueue": [ended]}))
	keeper.adopt(_answer({"asOf": "2027-01-15T08:00:30.000Z"}))

	assert_eq(told, ["ended", "sped up"])


func test_an_order_does_not_have_to_start_a_job() -> void:
	keeper.adopt(_answer({}))
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_give_order(results, null)
	connection.answer(200, BaseViews.EMPTY)

	assert_true(results[0].ok)
	assert_eq(told, [])


func test_does_not_take_another_research_for_the_one_just_ordered() -> void:
	var other := BaseViews.research("other", "logistics", 1, 600)
	keeper.adopt(_answer({}))
	keeper.adopt(_answer({"researchQueue": [other]}), FourXResearch.new("ordered", 0, "archery", 1))

	assert_eq(told, ["ordered"])


## The level before it was still running when the order was given, so the client expected that one.
func test_tells_the_level_that_a_research_has_reached() -> void:
	var ordered := FourXResearch.new("ordered", 0, "archery", 1)
	keeper.adopt(_answer({"research": {"archery": 1}}))
	keeper.adopt(_answer({"research": {"archery": 2}}), ordered)

	assert_eq(told, ["ordered"])
	assert_eq(ordered.level, 2)


func test_does_not_take_a_build_in_another_slot_for_the_one_just_ordered() -> void:
	var other := BaseViews.build("other", "farm", 1, 600, 1)
	var ordered := FourXBuild.new("ordered", 0, "farm", 2, 1)
	keeper.adopt(_answer({}))
	keeper.adopt(_answer({"buildings": {"farm": [1, 0, 1]}, "buildQueue": [other]}), ordered)

	assert_eq(told, ["ordered"])


## The same for a build.
func test_tells_the_level_that_a_building_has_reached() -> void:
	var ordered := FourXBuild.new("ordered", 0, "farm", 1, 1)
	keeper.adopt(_answer({"buildings": {"farm": [5, 1]}}))
	keeper.adopt(_answer({"buildings": {"farm": [5, 2]}}), ordered)

	assert_eq(told, ["ordered"])
	assert_eq(ordered.level, 2)


func test_knows_a_research_it_ordered_by_another_level() -> void:
	var started := BaseViews.research("started", "archery", 2, 600)
	keeper.adopt(_answer({"research": {"archery": 1}}))
	keeper.adopt(
		_answer({"research": {"archery": 1}, "researchQueue": [started]}),
		FourXResearch.new("ordered", 0, "archery", 1)
	)

	assert_eq(told, [])


func test_says_when_it_can_not_read_the_answer_to_an_order() -> void:
	keeper.adopt(_answer({}))
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_give_order(results, FourXTraining.new("ordered", 0, "guard", 3))
	connection.answer(201, {"id": "base-1", "shape": "round"})

	assert_eq(results[0].reason, FourXResult.ANSWER_UNREADABLE)
	assert_ne(results[0].message, "")
	assert_eq(told, [])


func _note(job: FourXJob) -> void:
	told.append(job.id)


func _answer(fields: Dictionary) -> Answer:
	var answer := Answer.of(200, JSON.stringify(fields.merged(BaseViews.EMPTY)))
	answer.sent_ticks_ms = clock.ticks_ms()
	answer.received_ticks_ms = clock.ticks_ms()
	return answer


func _give_order(results: Array[FourXResult], job: FourXJob) -> void:
	results.append(await keeper.give_order("training", {}, job))
