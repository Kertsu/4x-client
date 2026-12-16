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


func test_says_when_it_can_not_read_the_answer_to_an_order() -> void:
	keeper.adopt(_answer({}))
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_give_order(results)
	connection.answer(201, {"id": "base-1", "shape": "round"})

	assert_eq(results[0].reason, FourXResult.ANSWER_UNREADABLE)
	assert_ne(results[0].message, "")
	assert_eq(told, [])


func _note(job: FourXJob) -> void:
	told.append(job.id)


func _answer(fields: Dictionary) -> Answer:
	return Answer.of(200, JSON.stringify(fields.merged(BaseViews.EMPTY)))


func _give_order(results: Array[FourXResult]) -> void:
	results.append(
		await keeper.give_order("training", {}, FourXTraining.new("ordered", 0, "guard", 3))
	)
