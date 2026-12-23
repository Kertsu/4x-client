extends GutTest

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const BaseKeeper := preload("res://addons/4x_client/base/base_keeper.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Courier := preload("res://addons/4x_client/connection/courier.gd")
const HandClock := preload("res://tests/support/hand_clock.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const ScriptedConnection := preload("res://tests/support/scripted_connection.gd")

var clock: HandClock
var connection: ScriptedConnection
var keeper: BaseKeeper
## The jobs it told, by id, and the perks, by their item.
var told: Array[String]


func before_each() -> void:
	clock = HandClock.new()
	connection = ScriptedConnection.new()
	keeper = BaseKeeper.new(Courier.new(connection, clock), clock, Callable(), _group_of)
	told = []
	keeper.job_finished.connect(_note)
	keeper.perk_ended.connect(func(perk: FourXPerk) -> void: told.append(perk.item_id))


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


## Such as a shield, when the player attacks somebody. No game can do that through the client yet,
## and neither can the fake server.
func test_tells_a_perk_that_ended_before_its_time_and_when_that_was() -> void:
	keeper.adopt(_answer({"perks": [BaseViews.perk("shield", -10, 600)]}))
	var ends: Array[int] = []
	keeper.perk_ended.connect(func(perk: FourXPerk) -> void: ends.append(perk.ends_ms))
	keeper.adopt(_answer({"perks": [BaseViews.perk("small tent", 0, 600)]}))
	keeper.adopt(_answer({}))

	assert_eq(told, ["shield", "small tent"])
	assert_eq(ends, [BaseViews.AS_OF_MS, BaseViews.AS_OF_MS], "they don't end in the future")


func test_does_not_tell_a_perk_that_another_one_of_its_group_replaced() -> void:
	keeper.adopt(_answer({"perks": [BaseViews.perk("small tent", -10, 600)]}))
	keeper.adopt(_answer({"perks": [BaseViews.perk("big tent", 0, 900)]}))
	keeper.adopt(_answer({"perks": [BaseViews.perk("big tent", 0, 900)]}))
	assert_eq(told, [])

	# The next one began at the very moment at which this one ended by itself.
	var next := BaseViews.perk("big tent", 900, 990)
	keeper.adopt(_answer({"asOf": "2027-01-15T08:15:00.000Z", "perks": [next]}))
	assert_eq(told, ["big tent"])


## The answer to the order came so late that the first perk would be over too by then.
func test_does_not_tell_a_perk_that_was_replaced_a_while_ago() -> void:
	keeper.adopt(_answer({"perks": [BaseViews.perk("small tent", -10, 5)]}))
	var perks := [BaseViews.perk("big tent", 3, 900)]
	keeper.adopt(_answer({"asOf": "2027-01-15T08:00:30.000Z", "perks": perks}))

	assert_eq(told, [])


## A pack that was changed can have put two that are running in one group.
func test_a_perk_that_began_long_ago_replaces_nothing() -> void:
	var small := BaseViews.perk("small tent", -10, 20)
	var big := BaseViews.perk("big tent", -20, 600)
	keeper.adopt(_answer({"perks": [big, small]}))
	keeper.adopt(_answer({"asOf": "2027-01-15T08:00:30.000Z", "perks": [big]}))

	assert_eq(told, ["small tent"])


func test_tells_jobs_and_perks_in_the_order_they_ended() -> void:
	var build := BaseViews.build("build", "hall", 2, 5)
	var training := BaseViews.training("training", "guard", 3, 20)
	var fields := {"buildQueue": [build], "trainingQueue": [training]}
	keeper.adopt(_answer(fields.merged({"perks": [BaseViews.perk("shield", -10, 10)]})))
	clock.advance(10)
	assert_eq(told, ["build", "shield"])
	keeper.adopt(_answer({"asOf": "2027-01-15T08:00:30.000Z"}))

	assert_eq(told, ["build", "shield", "training"])


func test_says_when_it_can_not_read_the_answer_to_an_order() -> void:
	keeper.adopt(_answer({}))
	var results: Array[FourXResult] = []
	@warning_ignore("missing_await")
	_give_order(results, FourXTraining.new("ordered", 0, "guard", 3))
	connection.answer(201, {"id": "base-1", "shape": "round"})

	assert_eq(results[0].reason, FourXResult.ANSWER_UNREADABLE)
	assert_ne(results[0].message, "")
	assert_eq(told, [])


## Whoever counts what happens hears of it before the game does, and then a question reads it again.
func test_says_that_things_moved_on_before_it_tells_the_news() -> void:
	var order: Array[String] = []
	keeper.moved_on.connect(func() -> void: order.append("moved on"))
	keeper.changed.connect(func() -> void: order.append("changed"))
	keeper.adopt(_answer({"buildQueue": [BaseViews.build("build", "hall", 2, 5)]}))
	assert_eq(order, ["changed"])

	order.clear()
	clock.advance(5)
	assert_eq(order[0], "moved on")
	assert_has(order, "changed")

	keeper.adopt(_answer({"buildQueue": [BaseViews.build("next", "hall", 3, 600)]}))
	order.clear()
	keeper.adopt(_answer({}))
	assert_eq(order, ["moved on", "changed"])


func test_says_that_things_moved_on_before_it_tells_the_base_after_an_order() -> void:
	keeper.adopt(_answer({}))
	var order: Array[String] = []
	keeper.moved_on.connect(func() -> void: order.append("moved on"))
	keeper.changed.connect(func() -> void: order.append("changed"))
	@warning_ignore("missing_await")
	_give_order([], null)
	connection.answer(200, _view_after(1))

	assert_eq(order, ["moved on", "changed"])


## Another server answers, and there the build still runs. Its end is told once, but only now has
## that server counted it.
func test_things_move_on_again_when_a_job_ends_on_a_server_that_is_behind() -> void:
	var build := BaseViews.build("build", "hall", 2, 5)
	keeper.adopt(_answer({"buildQueue": [build]}))
	clock.advance(5)
	connection.answer(200, _view_after(3).merged({"buildQueue": [build]}, true))
	var moves: Array[bool] = []
	keeper.moved_on.connect(func() -> void: moves.append(true))
	clock.advance(1.9)
	assert_eq(moves.size(), 0)

	clock.advance(0.1)
	assert_eq(moves.size(), 1)
	assert_eq(told, ["build"])


func test_things_move_on_twice_more_after_a_job_for_servers_that_are_behind() -> void:
	keeper.adopt(_answer({"buildQueue": [BaseViews.build("build", "hall", 2, 5)]}))
	clock.advance(5)
	connection.answer(200, _view_after(5))
	var moves: Array[bool] = []
	keeper.moved_on.connect(func() -> void: moves.append(true))
	clock.advance(4.9)
	assert_eq(moves.size(), 0)
	clock.advance(0.1)
	assert_eq(moves.size(), 1)
	clock.advance(54.9)
	assert_eq(moves.size(), 1)
	clock.advance(0.1)
	assert_eq(moves.size(), 2)
	clock.advance(600)
	assert_eq(moves.size(), 2)
	assert_eq(connection.sent.size(), 1, "the base isn't read for it")


func test_things_move_on_when_a_job_is_gone_or_an_order_is_decided() -> void:
	var moves: Array[bool] = []
	keeper.adopt(_answer({"buildQueue": [BaseViews.build("build", "hall", 2, 600)]}))
	keeper.moved_on.connect(func() -> void: moves.append(true))
	keeper.adopt(_answer({}))
	assert_eq(moves.size(), 1)

	keeper.adopt(_answer({}))
	assert_eq(moves.size(), 1)

	@warning_ignore("missing_await")
	_give_order([], null)
	assert_eq(moves.size(), 1)
	connection.answer(409, {"error": "QUEUE_BUSY"})
	assert_eq(moves.size(), 2)


## The server counts perks when they are used, and not when they end.
func test_nothing_moves_on_when_a_perk_ends() -> void:
	var moves: Array[bool] = []
	keeper.adopt(_answer({"perks": [BaseViews.perk("shield", -10, 5)]}))
	keeper.moved_on.connect(func() -> void: moves.append(true))
	clock.advance(5)
	assert_eq(told, ["shield"])
	connection.answer(200, _view_after(5))
	clock.advance(70)

	assert_eq(moves, [])


func test_reads_the_base_again_when_the_server_may_have_paid() -> void:
	_keep_with_payments_every(60)
	keeper.adopt(_answer({}))
	clock.advance(59.9)
	assert_eq(connection.sent.size(), 0)
	clock.advance(0.1)
	assert_eq(connection.sent.size(), 1)

	connection.answer(200, _view_after(60))
	clock.advance(59.9)
	assert_eq(connection.sent.size(), 1)
	clock.advance(0.1)
	assert_eq(connection.sent.size(), 2)


## Another server answers, and there it is still a second before the end of the day.
func test_reads_once_more_when_the_answer_is_from_before_the_payment() -> void:
	_keep_with_payments_every(60)
	keeper.adopt(_answer({}))
	clock.advance(60)
	connection.answer(200, _view_after(59))
	clock.advance(0.9)
	assert_eq(connection.sent.size(), 1)
	clock.advance(0.1)
	assert_eq(connection.sent.size(), 2)


func _group_of(item_id: String) -> String:
	return "tents" if item_id.ends_with("tent") else item_id


func _note(job: FourXJob) -> void:
	told.append(job.id)


## In the view of the tests, the day starts at a whole number of these.
func _keep_with_payments_every(seconds: int) -> void:
	var every_ms := seconds * 1000
	var next := func(after_ms: int) -> int: return (after_ms / every_ms + 1) * every_ms
	keeper = BaseKeeper.new(Courier.new(connection, clock), clock, next)


func _view_after(seconds: int) -> Dictionary:
	var as_of := IsoTime.from_unix_ms(BaseViews.AS_OF_MS + seconds * 1000)
	return {"asOf": as_of}.merged(BaseViews.EMPTY)


func _answer(fields: Dictionary) -> Answer:
	var answer := Answer.of(200, JSON.stringify(fields.merged(BaseViews.EMPTY)))
	answer.sent_ticks_ms = clock.ticks_ms()
	answer.received_ticks_ms = clock.ticks_ms()
	return answer


func _give_order(results: Array[FourXResult], job: FourXJob) -> void:
	results.append(await keeper.give_order("training", {}, job))
