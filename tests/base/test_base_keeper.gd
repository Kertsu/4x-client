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
## The jobs it told, by id, the perks, by their item, and for marches "m1 won" and "m1 home".
var told: Array[String]


func before_each() -> void:
	clock = HandClock.new()
	connection = ScriptedConnection.new()
	keeper = BaseKeeper.new(Courier.new(connection, clock), clock, Callable(), _group_of)
	told = []
	keeper.job_finished.connect(_note)
	keeper.perk_ended.connect(func(perk: FourXPerk) -> void: told.append(perk.item_id))
	_listen_to_marches()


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


## The moment gets known, or changes, long after the base was read.
func test_a_payment_that_gets_known_later_counts() -> void:
	var known: Array[int] = [BaseKeeper.BaseState.NEVER_MS]
	var next := func(after_ms: int) -> int:
		return known[0] if known[0] > after_ms else BaseKeeper.BaseState.NEVER_MS
	keeper = BaseKeeper.new(Courier.new(connection, clock), clock, next)
	keeper.adopt(_answer({}))
	clock.advance(10)
	known[0] = BaseViews.AS_OF_MS + 30_000
	clock.advance(19.9)
	assert_eq(connection.sent.size(), 0)
	clock.advance(0.1)
	assert_eq(connection.sent.size(), 1)
	clock.advance(20)
	assert_eq(connection.sent.size(), 1, "it waits for the answer")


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


## The first base is how the player finds things. Later everything is news.
func test_tells_what_marches_do_from_the_first_base_on() -> void:
	var before := [
		BaseViews.march("home", "den", -9, -3, "attacker"),
		BaseViews.march("back", "den", -3, 3, "defender"),
		BaseViews.march("out", "den", 3, 9),
	]
	keeper.adopt(_answer({"marches": before}))
	assert_eq(told, [])

	(
		keeper
		. adopt(
			_answer(
				{
					"marches":
					[
						before[0],
						BaseViews.march("back", "den", -3, -2, "defender"),
						BaseViews.march("out", "den", -1, 3, "draw"),
						BaseViews.march("new", "den", -8, -4, "no-target"),
					]
				}
			)
		)
	)
	assert_eq(told, ["new no-target", "new home", "back home", "out draw"])


func test_tells_marches_and_jobs_in_the_order_it_happened() -> void:
	var build := BaseViews.build("build", "hall", 2, 5)
	var training := BaseViews.training("training", "guard", 1, 9)
	keeper.adopt(
		_answer(
			{
				"buildQueue": [build],
				"trainingQueue": [training],
				"marches": [BaseViews.march("m1", "den", 4, 9), BaseViews.march("m2", "den", 6, 9)]
			}
		)
	)
	(
		keeper
		. adopt(
			_answer(
				{
					"asOf": "2027-01-15T08:00:10.000Z",
					"marches":
					[
						_over(BaseViews.march("m1", "den", 4, 9, "attacker")),
						_over(BaseViews.march("m2", "den", 6, 9, "attacker")),
					]
				}
			)
		)
	)
	assert_eq(told, ["m1 won", "build", "m2 won", "training", "m1 home", "m2 home"])


## Another server can be a little behind, and say again that the march is still on its way.
func test_tells_nothing_twice_when_a_server_is_behind() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 1, 9)]}))
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 0, 9, "attacker")]}))
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 1, 9)]}))
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 0, 9, "attacker")]}))
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", -9, 0, "attacker")]}))
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", -9, 1, "attacker")]}))
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", -9, 0, "attacker")]}))
	assert_eq(told, ["m1 won", "m1 home"])


func test_a_march_that_was_called_back_only_comes_home() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 1, 9)]}))
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 0, 1, "recalled")]}))
	assert_eq(told, [])
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", -1, 0, "recalled")]}))
	assert_eq(told, ["m1 home"])


## The server keeps only a few of those that came home.
func test_tells_that_a_march_is_home_when_the_server_forgot_it() -> void:
	(
		keeper
		. adopt(
			_answer(
				{
					"marches":
					[
						BaseViews.march("out", "den", 1, 9),
						BaseViews.march("back", "den", -1, 9, "attacker"),
						BaseViews.march("recalled", "den", -1, 9, "recalled"),
						BaseViews.march("home", "den", -9, -1, "attacker"),
					]
				}
			)
		)
	)
	keeper.march_returned.connect(
		func(march: FourXMarch) -> void: assert_eq(march.phase, FourXMarch.HOME, march.id)
	)
	keeper.adopt(_answer({}))
	keeper.adopt(_answer({}))
	assert_eq(told, ["out ", "out home", "back home", "recalled home"], "how it went is lost")


func test_tells_what_a_march_does_at_a_node_once_and_in_order() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", 1, 1)]}))
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", 0, 9)]}))
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", 1, 1)]}))
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", 0, 9)]}))
	assert_eq(told, ["m1 "], "also when another server is behind")
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", -9, 0, 5)]}))
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", -8, 1)]}))
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", -9, 0, 5)]}))
	assert_eq(told, ["m1 ", "m1 took 5"])
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", -20, -2, 5)]}))
	assert_eq(told, ["m1 ", "m1 took 5", "m1 home"])

	var late := BaseViews.node_march("m2", "meadow", -20, -2, 5)
	keeper.adopt(_answer({"marches": [late]}))
	assert_eq(told.slice(3), ["m2 gathered", "m2 took 5", "m2 home"])


func test_a_node_that_is_empty_or_taken_has_nobody_gathering() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", 1, 1)]}))
	for outcome: String in ["no-target", "occupied"]:
		told.clear()
		var march := BaseViews.node_march(outcome, "meadow", -9, -2, 0)
		march["result"] = {"outcome": outcome}
		keeper.adopt(_answer({"marches": [march]}))
		assert_does_not_have(told, "%s took 0" % outcome)
		assert_has(told, "%s %s" % [outcome, outcome])
		assert_has(told, "%s home" % outcome)


## One that was at its node has gathered there, although nobody can say how much any more. Of the
## other one that isn't known.
func test_tells_that_a_march_left_its_node_when_the_server_forgot_it() -> void:
	var marches := [
		BaseViews.node_march("there", "meadow", -3, 5), BaseViews.node_march("out", "meadow", 2, 2)
	]
	keeper.adopt(_answer({"marches": marches}))
	keeper.adopt(_answer({}))
	assert_eq(told, ["out ", "out home", "there took 0", "there home"])


## A server says at the very moment of the arrival that it gathers. That is no reason to ask again.
func test_does_not_ask_again_before_a_march_leaves_its_node() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", 0, 25)]}))
	clock.advance(24.9)
	assert_eq(connection.pending_count(), 0)
	clock.advance(0.1)
	assert_eq(connection.pending_count(), 1)


## Somebody can have come for the node, and nobody tells.
func test_looks_every_half_minute_while_a_march_gathers() -> void:
	var gathering := [BaseViews.node_march("m1", "meadow", 0, 600)]
	keeper.adopt(_answer({"marches": gathering}))
	clock.advance(29.9)
	assert_eq(connection.sent.size(), 0)
	clock.advance(0.1)
	assert_eq(connection.sent.size(), 1)

	# As long as that one is under way, there is no other.
	clock.advance(75)
	assert_eq(connection.sent.size(), 1)
	connection.answer(200, _later(gathering, 105))
	clock.advance(29)
	assert_eq(connection.sent.size(), 1)
	clock.advance(1)
	assert_eq(connection.sent.size(), 2)


func test_goes_on_looking_after_a_refused_look() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.node_march("m1", "meadow", 0, 600)]}))
	for looks: int in [1, 2, 3]:
		clock.advance(29.9)
		assert_eq(connection.sent.size(), looks - 1)
		clock.advance(0.1)
		assert_eq(connection.sent.size(), looks)
		connection.answer(403, {"error": "FORBIDDEN"})


## Whoever has just read the base has looked.
func test_every_answer_counts_as_a_look() -> void:
	var gathering := [BaseViews.node_march("m1", "meadow", 0, 600)]
	keeper.adopt(_answer({"marches": gathering}))
	clock.advance(20)
	keeper.adopt(_answer(_later(gathering, 20)))
	clock.advance(29)
	assert_eq(connection.sent.size(), 0)
	clock.advance(1.1)
	assert_eq(connection.sent.size(), 1)


func test_looks_at_no_march_that_does_not_gather() -> void:
	var marches := [
		BaseViews.node_march("out", "meadow", 600, 600),
		BaseViews.node_march("back", "meadow", -900, 600, 5),
		BaseViews.march("m1", "den", 600, 700),
	]
	marches[1]["phase"] = "returning"
	keeper.adopt(_answer({"marches": marches}))
	clock.advance(599)
	assert_eq(connection.sent.size(), 0)


## Nobody knows how it went before the server says so.
func test_waits_for_the_server_to_tell_how_a_march_went() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 3, 6)]}))
	var changes: Array[int] = []
	keeper.changed.connect(func() -> void: changes.append(1))
	clock.advance(3)
	assert_eq(connection.pending_count(), 1, "it asks right then")
	assert_eq(changes.size(), 1, "it turned around")
	assert_eq(told, [])


## The server counts a beaten army at the arrival, and what it says about the march can come later.
func test_things_move_on_when_a_march_arrives_and_when_it_is_told() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 3, 600)]}))
	keeper.moved_on.connect(func() -> void: told.append("moved on"))
	clock.advance(3)
	assert_eq(told, ["moved on"])

	connection.answer(200, _view_with([BaseViews.march("m1", "den", 0, 597, "attacker")]))
	assert_eq(told, ["moved on", "moved on", "m1 won"])
	clock.advance(60)
	assert_eq(told.count("moved on"), 4, "and twice more for servers that are behind")


## A server that knows of it already, at the very moment, isn't asked again and again.
func test_asks_only_once_for_every_move() -> void:
	keeper.adopt(_answer({"marches": [BaseViews.march("m1", "den", 0, 600, "attacker")]}))
	clock.advance(4.9)
	assert_eq(connection.sent.size(), 0)


func _listen_to_marches() -> void:
	keeper.march_arrived.connect(
		func(march: FourXMarch) -> void: told.append("%s %s" % [march.id, march.outcome])
	)
	keeper.march_gathered.connect(
		func(march: FourXMarch) -> void:
			told.append("%s took %d" % [march.id, march.reward.resources.get("food", 0)])
	)
	keeper.march_returned.connect(
		func(march: FourXMarch) -> void: told.append("%s home" % march.id)
	)


func _view_with(marches: Array) -> Dictionary:
	return BaseViews.EMPTY.merged({"marches": marches}, true)


func _later(marches: Array, seconds: float) -> Dictionary:
	var as_of := IsoTime.from_unix_ms(BaseViews.AS_OF_MS + int(seconds * 1000))
	return _view_with(marches).merged({"asOf": as_of}, true)


## As it is when it has come home since.
func _over(march: Dictionary) -> Dictionary:
	return march.merged({"phase": "done"}, true)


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
