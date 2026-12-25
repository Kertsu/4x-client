extends GutTest

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")

const AS_OF_MS := BaseViews.AS_OF_MS


func test_amounts_go_up_to_the_limit_and_stop_there() -> void:
	var base := _with_resource(400, 1000, 3600)

	assert_eq(base.amount_at("food", _after(0)), 400.0)
	assert_eq(base.amount_at("food", _after(90)), 490.0)
	assert_eq(base.amount_at("food", _after(600)), 1000.0)
	assert_eq(base.amount_at("food", _after(86_400)), 1000.0)


func test_amounts_go_down_to_zero_and_stop_there() -> void:
	var base := _with_resource(400, 1000, -3600)

	assert_eq(base.amount_at("food", _after(90)), 310.0)
	assert_eq(base.amount_at("food", _after(400)), 0.0)
	assert_eq(base.amount_at("food", _after(86_400)), 0.0)


func test_keeps_what_is_above_the_limit() -> void:
	var base := _with_resource(1500, 1000, 3600)

	assert_eq(base.amount_at("food", _after(600)), 1500.0)


func test_a_resource_without_a_limit_goes_on() -> void:
	var base := _with_resource(5, null, 3600)

	assert_eq(base.storage_of("food"), INF)
	assert_eq(base.amount_at("food", _after(86_400)), 86_405.0)


func test_there_is_room_up_to_the_limit() -> void:
	assert_eq(_with_resource(900, 1000, 0).room_for("food", _after(3600)), 100.0)
	var rising := _with_resource(900, 1000, 3600)
	assert_eq(rising.room_for("food", _after(50)), 50.0)
	assert_eq(rising.room_for("food", _after(500)), 0.0)
	var falling := _with_resource(1000, 1000, -3600)
	assert_eq(falling.room_for("food", _after(50)), 50.0)
	assert_eq(falling.room_for("food", _after(5000)), 1000.0)
	assert_eq(_with_resource(1500, 1000, 0).room_for("food", _after(0)), 0.0)
	assert_eq(_with_resource(5, null, 3600).room_for("food", _after(9)), INF)


## What comes in by itself pays the debt first, so a full store has no more room for it later.
func test_a_debt_makes_room_until_it_is_paid() -> void:
	var fields := {
		"resources": {"food": BaseViews.resource(1000, 1000, 3600)}, "debt": {"food": 50}
	}
	var base := BaseViews.state(fields)
	assert_eq(base.room_for("food", _after(0)), 50.0)
	assert_eq(base.room_for("food", _after(20)), 30.0)
	assert_eq(base.room_for("food", _after(500)), 0.0)


func test_a_job_counts_from_the_moment_it_ends() -> void:
	var base := (
		BaseViews
		. state(
			{
				"buildings": {"hall": [1], "farm": [2]},
				"units": {"guard": 3},
				"buildQueue": [BaseViews.build("b1", "hall", 2, 60)],
				"trainingQueue":
				[
					BaseViews.training("t1", "guard", 5, 30),
					BaseViews.training("t2", "guard", 7, 90)
				],
			}
		)
	)

	assert_eq(base.level_at("hall", 0, _after(59.999)), 1)
	assert_eq(base.builds_at(_after(59.999)).size(), 1)
	assert_eq(base.level_at("hall", 0, _after(60)), 2)
	assert_eq(base.builds_at(_after(60)).size(), 0)
	assert_eq(base.level_at("farm", 0, _after(60)), 2)

	assert_eq(base.units_at("guard", _after(29)), 3)
	assert_eq(base.units_at("guard", _after(30)), 8)
	assert_eq(base.trainings_at(_after(30)).size(), 1)
	assert_eq(base.units_at("guard", _after(90)), 15)


func test_every_slot_of_a_building_has_its_own_level() -> void:
	var base := (
		BaseViews
		. state(
			{
				"buildings": {"farm": [3, 0, 1]},
				"buildQueue":
				[
					BaseViews.build("b1", "farm", 1, 60, 1),
					BaseViews.build("b2", "farm", 2, 60, 2),
					BaseViews.build("b3", "farm", 1, 90, 4),
				],
			}
		)
	)

	assert_eq(_levels(base, "farm", 59), [3, 0, 1])
	assert_eq(_levels(base, "farm", 60), [3, 1, 2])
	assert_eq(_levels(base, "farm", 90), [3, 1, 2, 0, 1])
	assert_eq(_levels(base, "farm", 0), [3, 0, 1], "asking changes nothing")
	assert_eq(base.level_at("farm", 1, _after(60)), 1)
	assert_eq(base.level_at("farm", 2, _after(60)), 2)
	assert_eq(base.builds_at(_after(0))[1].slot, 2)


func test_a_slot_it_does_not_have_is_empty() -> void:
	var base := BaseViews.state({"buildings": {"farm": [3, 2]}})

	assert_eq(base.level_at("farm", 2, _after(0)), 0)
	assert_eq(base.level_at("farm", -1, _after(0)), 0)
	assert_eq(_levels(base, "hall", 0), [])


func test_research_counts_from_the_moment_it_ends() -> void:
	var base := (
		BaseViews
		. state(
			{
				"research": {"archery": 1, "fletching": 1},
				"researchQueue":
				[
					BaseViews.research("r1", "archery", 2, 60),
					BaseViews.research("r2", "logistics", 1, 90)
				],
			}
		)
	)

	assert_eq(base.research_level_at("archery", _after(59.999)), 1)
	assert_eq(base.researches_at(_after(59.999)).size(), 2)
	assert_eq(base.research_level_at("archery", _after(60)), 2)
	assert_eq(base.researches_at(_after(60)).size(), 1)
	assert_eq(base.research_level_at("logistics", _after(60)), 0)
	assert_eq(base.research_level_at("fletching", _after(60)), 1)
	assert_eq(base.jobs().size(), 2)


func test_reads_a_base_without_research() -> void:
	var view := BaseViews.EMPTY.duplicate(true)
	view.erase("research")
	view.erase("researchQueue")
	view["queueLimits"] = {"build": 1, "training": 1}
	var problems: Array[String] = []
	var base := BaseState.of(JsonRecord.of(view, "", problems))

	assert_eq(problems, [])
	assert_eq(base.researches_at(_after(0)), [])
	assert_eq(base.research_queues, 0)


func test_knows_where_it_stands() -> void:
	var base := BaseViews.state({"mapWorldId": "world-7", "position": {"x": 8, "y": 3}, "size": 3})

	assert_eq([base.map_world_id, base.home_world_id], ["world-7", "world-1"])
	assert_eq(base.place, Rect2i(8, 3, 3, 3))


func test_has_no_role_before_one_is_chosen() -> void:
	assert_eq(BaseViews.state({}).role, "")
	assert_eq(BaseViews.state({"role": "mason"}).role, "mason")


func test_a_perk_runs_until_the_moment_it_ends() -> void:
	var base := BaseViews.state({"perks": [BaseViews.perk("builder", -10, 50)]})

	assert_eq(base.perks_at(_after(49.999)).size(), 1)
	assert_eq(base.perks_at(_after(50)), [])
	assert_eq(base.perks()[0].item_id, "builder")
	assert_eq(base.perks()[0].started_ms, _after(-10))
	assert_eq(base.perks()[0].ends_ms, _after(50))
	assert_eq(BaseViews.state({}).perks(), [])


func test_knows_when_the_next_job_or_perk_ends() -> void:
	var base := (
		BaseViews
		. state(
			{
				"buildQueue": [BaseViews.build("b1", "hall", 2, 60)],
				"trainingQueue": [BaseViews.training("t1", "guard", 5, 30)],
				"researchQueue": [BaseViews.research("r1", "archery", 1, 45)],
				"perks": [BaseViews.perk("builder", -10, 50)],
			}
		)
	)

	assert_eq(base.next_end_after(_after(0)), _after(30))
	assert_eq(base.next_end_after(_after(30)), _after(45))
	assert_eq(base.next_end_after(_after(45)), _after(50))
	assert_eq(base.next_job_end_after(_after(45)), _after(60))
	assert_eq(base.next_end_after(_after(50)), _after(60))
	assert_eq(base.next_end_after(_after(60)), BaseState.NEVER_MS)


func test_knows_the_marches_against_hostile_armies() -> void:
	var rally := BaseViews.march("m3", "den", 5, 10)
	rally["rallyId"] = "r1"
	var base := (
		BaseViews
		. state(
			{
				"marches":
				[
					BaseViews.march("m1", "den", -9, -3, "attacker"),
					BaseViews.march("m2", "", 5, 10),
					rally,
					BaseViews.march("m4", "cave", 5, 10),
				],
				"reinforcing": [{"id": "r1"}],
				"marchLimit": 4,
				"marchSize": 50,
			}
		)
	)

	var ids := base.marches().map(func(march: FourXMarch) -> String: return march.id)
	assert_eq(ids, ["m1", "m4"], "the client knows no other kinds yet")
	assert_eq([base.march_limit, base.marches_out, base.march_size], [4, 4, 50])
	assert_eq(base.find_march("m4").army, {"guard": 2})
	assert_null(base.find_march("m2"))
	assert_eq(BaseViews.state({}).march_size, BaseState.NO_LIMIT)


func test_knows_how_a_march_went() -> void:
	var cases := {
		"attacker": FourXMarch.WON,
		"defender": FourXMarch.LOST,
		"draw": FourXMarch.DRAW,
		"no-target": FourXMarch.NO_TARGET,
		"recalled": FourXMarch.RECALLED,
		"": "",
	}
	for result: String in cases:
		var base := BaseViews.state({"marches": [BaseViews.march("m1", "den", -3, 3, result)]})
		var march := base.marches()[0]
		var expected: String = cases[result]
		assert_eq(march.outcome, expected)
		assert_eq(march.losses.is_empty(), result not in ["attacker", "defender", "draw"])


## Units that lost nobody aren't among the losses.
func test_leaves_out_who_lost_nobody() -> void:
	var march := BaseViews.march("m1", "den", -3, 3, "attacker")
	march["result"]["attackerLosses"] = {"guard": 0, "carrier": 2}

	assert_eq(BaseViews.state({"marches": [march]}).marches()[0].losses, {"carrier": 2})


## What the answer has already isn't ahead any more, also when that happened at this very moment.
func test_knows_when_the_next_march_arrives_or_comes_home() -> void:
	var out := BaseViews.state({"marches": [BaseViews.march("m1", "den", 5, 10)]})
	assert_eq(out.next_move_after(_after(0)), _after(5))
	assert_eq(out.next_move_after(_after(5)), _after(10))
	assert_eq(out.next_move_after(_after(10)), BaseState.NEVER_MS)

	var arrived := BaseViews.state({"marches": [BaseViews.march("m1", "den", 0, 5, "draw")]})
	assert_eq(arrived.next_move_after(_after(-1)), _after(5))
	var home := BaseViews.state({"marches": [BaseViews.march("m1", "den", -5, 0, "draw")]})
	assert_eq(home.next_move_after(_after(-1)), BaseState.NEVER_MS)


## Until it is there, nobody knows when it leaves the node, or whether it could gather at all.
func test_knows_when_a_march_leaves_its_node() -> void:
	var out := BaseViews.state({"marches": [BaseViews.node_march("m1", "meadow", 5, 5)]})
	assert_eq(out.next_move_after(_after(0)), _after(5))
	assert_eq(out.next_move_after(_after(5)), BaseState.NEVER_MS)

	# The answer is from the very moment at which it arrived.
	var there := BaseViews.state({"marches": [BaseViews.node_march("m1", "meadow", 0, 10)]})
	assert_eq(there.next_move_after(_after(-1)), _after(10))
	assert_eq(there.next_move_after(_after(10)), BaseState.NEVER_MS)
	var left := BaseViews.state({"marches": [BaseViews.node_march("m1", "meadow", -9, 0, 7)]})
	assert_eq(left.next_move_after(_after(-1)), _after(2))


func test_knows_what_a_march_does_at_a_node() -> void:
	var there := BaseViews.state({"marches": [BaseViews.node_march("m1", "meadow", -1, 10)]})
	var march := there.marches()[0]
	assert_eq([march.node_id, march.spawn_id, march.outcome], ["meadow", "", ""])
	assert_eq([march.leaves_ms, march.returns_ms], [_after(10), _after(12)])
	assert_true(march.has_arrived())
	assert_eq(march.seen_at(_after(9.9)).phase, FourXMarch.GATHERING)
	assert_eq(march.seen_at(_after(10)).phase, FourXMarch.RETURNING, "it can't stay longer")

	var left := BaseViews.state({"marches": [BaseViews.node_march("m1", "meadow", -9, -1, 7)]})
	march = left.marches()[0]
	assert_eq([march.phase, march.outcome], [FourXMarch.RETURNING, FourXMarch.GATHERED])
	assert_eq([march.reward.resources, march.losses], [{"food": 7}, {}])


## Another player drove it off, and nobody was left to carry anything.
func test_knows_who_fell_at_a_node() -> void:
	var beaten := BaseViews.node_march("m1", "meadow", -9, -1, 0)
	beaten["result"] = {"outcome": "gathered", "gathered": {}, "losses": {"guard": 2, "carrier": 0}}
	var march := BaseViews.state({"marches": [beaten]}).marches()[0]
	assert_eq([march.outcome, march.losses], [FourXMarch.GATHERED, {"guard": 2}])
	assert_eq(march.reward.resources, {})


func test_only_the_server_knows_whether_a_march_could_gather() -> void:
	var out := BaseViews.state({"marches": [BaseViews.node_march("m1", "meadow", 5, 5)]})
	assert_eq(out.marches()[0].seen_at(_after(60)).phase, FourXMarch.OUTBOUND)


func test_knows_when_a_resource_is_full_or_gone() -> void:
	var limits: Dictionary[String, Array] = {
		# The amount, its limit and its rate, and the seconds after which it is there for sure.
		"rising": [400, 1000, 3600, 600.0],
		# Amounts are rounded down, so up to one more than it says has to be used up first.
		"falling": [400, 1000, -3600, 401.0],
		"falling from almost nothing": [0, 1000, -3600, 1.0],
		"full": [1000, 1000, 3600, INF],
		# The amount is rounded down and the limit isn't.
		"full to a limit with a fraction": [100, 100.5, 3600, INF],
		"above the limit": [1500, 1000, 3600, INF],
		"standing still": [400, 1000, 0, INF],
		"without a limit": [400, null, 3600, INF],
	}

	for case: String in limits:
		var resource: Dictionary = BaseViews.resource.callv(limits[case].slice(0, 3))
		var base := BaseViews.state({"resources": {"food": resource}})
		var seconds: float = limits[case][3]
		var expected := BaseState.NEVER_MS if is_inf(seconds) else _after(seconds)
		assert_eq(base.next_limit_ms(), expected, case)


func test_the_first_resource_at_its_limit_counts() -> void:
	var base := (
		BaseViews
		. state(
			{
				"resources":
				{
					"food": BaseViews.resource(0, 1000, 3600),
					"wood": BaseViews.resource(99, 1000, -3600),
					"planks": BaseViews.resource(0, 500, 1800),
				}
			}
		)
	)

	assert_eq(base.next_limit_ms(), _after(100))


func test_tells_a_resource_from_an_item() -> void:
	var base := BaseViews.state(
		{"resources": {"food": BaseViews.resource(0, 100, 0)}, "items": {"key": 1}}
	)

	assert_true(base.has_resource("food"))
	assert_false(base.has_resource("key"))


## Three more are being healed, and are neither.
func test_the_wounded_are_not_at_home_until_they_are_healed() -> void:
	var fields := {
		"units": {"guard": 5},
		"wounded": {"guard": 2},
		"healQueue": [BaseViews.training("h1", "guard", 3, 60)],
		"hospitalCapacity": 30,
	}
	var base := BaseViews.state(fields)
	assert_eq([base.units_at("guard", _after(0)), base.wounded_of("guard")], [5, 2])
	assert_eq(base.hospital_capacity, 30)

	assert_eq(
		[base.units_at("guard", _after(59.999)), base.healings_at(_after(59.999)).size()], [5, 1]
	)
	assert_eq([base.units_at("guard", _after(60)), base.healings_at(_after(60)).size()], [8, 0])
	assert_eq([base.units_at("archer", _after(60)), base.wounded_of("guard")], [0, 2])
	assert_eq(base.next_job_end_after(_after(0)), _after(60))


func test_tells_one_healing_from_another() -> void:
	var healing := FourXHealing.new("h1", 0, "guard", 3)
	assert_true(healing.is_like(FourXHealing.new("", 9, "guard", 3)))
	assert_false(healing.is_like(FourXHealing.new("", 0, "archer", 3)))
	assert_false(healing.is_like(FourXHealing.new("", 0, "guard", 2)))
	assert_false(healing.is_like(FourXTraining.new("", 0, "guard", 3)))


func test_what_it_has_never_heard_of_is_nothing() -> void:
	var base := BaseViews.state({})

	assert_eq(base.amount_at("gems", _after(0)), 0.0)
	assert_eq(base.storage_of("gems"), 0.0)
	assert_eq(base.rate_of("gems"), 0.0)
	assert_eq(base.level_at("hall", 0, _after(0)), 0)
	assert_eq(base.research_level_at("archery", _after(0)), 0)
	assert_eq(base.units_at("guard", _after(0)), 0)
	assert_eq(base.wounded_of("guard"), 0)


func test_notes_what_it_can_not_read() -> void:
	var view := BaseViews.EMPTY.duplicate(true)
	view.erase("asOf")
	view["buildQueue"] = [{"id": "b1"}]
	var problems: Array[String] = []
	BaseState.of(JsonRecord.of(view, "", problems))

	assert_has(problems, "asOf should be a text")
	assert_has(problems, "buildQueue[0].buildingId should be a text")
	assert_has(problems, "buildQueue[0].slot should be a number")


func _with_resource(amount: float, cap: Variant, per_hour: float) -> BaseState:
	return BaseViews.state({"resources": {"food": BaseViews.resource(amount, cap, per_hour)}})


func _levels(base: BaseState, building_id: String, seconds: float) -> Array:
	return Array(base.levels_at(building_id, _after(seconds)))


func _after(seconds: float) -> int:
	return AS_OF_MS + roundi(seconds * 1000)
