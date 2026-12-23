extends GutTest
## Who gathers at the nodes of the fake server, and in which order. The meadow has 40, one a second.

const FakeMarch := preload("res://addons/4x_client/fake/fake_march.gd")
const FakeNodes := preload("res://addons/4x_client/fake/fake_nodes.gd")
const Gathering := preload("res://addons/4x_client/march/gathering.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const LEG_MS := 2000

var pack: Pack
var nodes: FakeNodes
## Who is on one side.
var are_allied := func(_base_id: String, _other_id: String) -> bool: return are_all_allied
var are_all_allied := true


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))
	are_all_allied = true
	nodes = _make_nodes()


func test_goes_by_the_arrival_and_not_by_who_left_first() -> void:
	var late := _send("a", 1, 2000)
	var early := _send("b", 1, 1000)
	nodes.settle_to(5999)
	assert_eq([_told(early).outcome, _told(late).outcome], ["", FakeMarch.OCCUPIED])
	nodes.settle_to(6000)
	assert_eq([_told(early).outcome, early.gathered], [FakeMarch.GATHERED, 5])
	assert_eq([early.returns_ms, late.returns_ms], [6000 + LEG_MS, 2000 + LEG_MS])


func test_goes_by_the_id_at_the_same_moment() -> void:
	var second := _send("b", 1, 1000)
	var first := _send("a", 1, 1000)
	nodes.settle_to(1000)
	assert_eq([_told(first).outcome, _told(second).outcome], ["", FakeMarch.OCCUPIED])


func test_who_comes_when_another_leaves_finds_it_free() -> void:
	var first := _send("a", 1, 1000)
	var second := _send("b", 1, 6000)
	nodes.settle_to(20_000)
	assert_eq([_told(first).gathered, _told(second).gathered], [5, 5])


## Looking every second or once at the end is the same.
func test_it_does_not_matter_when_somebody_looks() -> void:
	var outcomes: Array = []
	for step_ms: int in [100, 1000, 200_000]:
		nodes = _make_nodes()
		var marches := [
			_send("a", 9, 1000),
			_send("b", 9, 40_999),
			_send("c", 9, 100_999),
			_send("d", 9, 101_000)
		]
		for now_ms: int in range(step_ms, 200_001, step_ms):
			nodes.settle_to(now_ms)
		outcomes.append(
			marches.map(
				func(march: FakeMarch) -> Array: return [_told(march).outcome, march.gathered]
			)
		)
	var expected := [
		[FakeMarch.GATHERED, 40],
		[FakeMarch.OCCUPIED, 0],
		[FakeMarch.NO_TARGET, 0],
		[FakeMarch.GATHERED, 40],
	]
	assert_eq(outcomes, [expected, expected, expected])


func test_forgets_who_turned_around() -> void:
	_send("a", 1, 1000)
	var other := _send("b", 1, 2000)
	nodes.forget("a")
	nodes.settle_to(3000)
	assert_eq(_told(other).outcome, "")


func test_whoever_is_called_back_leaves_the_rest() -> void:
	var march := _send("a", 9, 1000)
	nodes.settle_to(4500)
	nodes.call_back(march, 4500)
	assert_eq([march.outcome, march.gathered], [FakeMarch.GATHERED, 3])
	assert_eq(march.returns_ms, 4500 + LEG_MS)
	assert_eq([nodes.find("meadow").left, nodes.find("meadow").occupied_by()], [37.0, ""])


func test_a_node_can_get_less_while_somebody_gathers() -> void:
	var march := _send("a", 9, 1000)
	nodes.set_left("meadow", 10, "", 4000)
	assert_eq(nodes.find("meadow").occupied_by(), "base a")
	nodes.settle_to(11_000)
	assert_eq([_told(march).gathered, march.returns_ms], [10, 11_000 + LEG_MS])


## It has 20 by then, and can't go back in time.
func test_a_node_can_get_less_than_somebody_has() -> void:
	var march := _send("a", 9, 1000)
	nodes.set_left("meadow", 4, "base a", 21_000)
	nodes.settle_to(21_000)
	assert_eq([_told(march).gathered, march.returns_ms], [4, 21_000 + LEG_MS])


func test_somebody_else_gets_the_node_of_a_march() -> void:
	var march := _send("a", 9, 1000)
	var late := _send("b", 9, 9000)
	nodes.set_left("meadow", 30, "other", 4000)
	assert_eq([_told(march).outcome, march.gathered], [FakeMarch.GATHERED, 3])
	assert_eq([nodes.find("meadow").left, nodes.find("meadow").occupied_by()], [30.0, "other"])
	nodes.settle_to(9000)
	assert_eq(_told(late).outcome, FakeMarch.OCCUPIED)


## It has no units there.
func test_whoever_is_no_ally_drives_a_stand_in_off() -> void:
	are_all_allied = false
	nodes.set_left("meadow", 30, "other", 1000)
	var march := _send("a", 9, 2000)
	nodes.settle_to(2000)
	assert_eq(nodes.find("meadow").occupied_by(), "base a")
	nodes.settle_to(32_000)
	assert_eq([_told(march).gathered, march.losses()], [30, {}])
	assert_eq(nodes.find("meadow").occupied_by(), "", "and doesn't come back")


func test_the_winner_takes_the_node() -> void:
	are_all_allied = false
	var holder := _send("a", 3, 1000)
	var coming := _send("b", 5, 3000)
	nodes.settle_to(3000)
	assert_eq([_told(holder).outcome, holder.gathered], [FakeMarch.GATHERED, 0])
	assert_eq([holder.losses(), holder.returns_ms], [{"guard": 3}, 3000 + LEG_MS])
	assert_eq([_told(coming).outcome, nodes.find("meadow").occupied_by()], ["", "base b"])
	assert_eq(coming.returns_ms, 3000 + 10_000 + LEG_MS, "with two of five left")
	nodes.settle_to(13_000)
	assert_eq([_told(coming).gathered, coming.losses()], [10, {"guard": 3}])


func test_whoever_does_not_win_leaves_the_node_to_the_holder() -> void:
	are_all_allied = false
	var holder := _send("a", 6, 1000)
	var coming := _send("b", 2, 3000)
	nodes.settle_to(3000)
	assert_eq([_told(coming).outcome, coming.losses()], [FakeMarch.FOUGHT, {"guard": 2}])
	assert_eq(coming.returns_ms, 3000 + LEG_MS)
	nodes.settle_to(20_999)
	assert_eq(_told(holder).outcome, "")
	nodes.settle_to(21_000)
	assert_eq([_told(holder).gathered, holder.losses()], [20, {"guard": 2}])
	assert_eq(nodes.defences_of("b"), [])
	var defence := nodes.defences_of("a")[0]
	assert_eq([defence.attacker_march_id, defence.attacker_base_id], ["b", "base b"])
	assert_eq([defence.at_ms, defence.dropped], [3000, 0])


## Of the 25 it has, the two that are left can carry 10.
func test_who_is_left_leaves_when_it_has_enough() -> void:
	are_all_allied = false
	var holder := _send("a", 6, 1000)
	_send("b", 4, 26_000)
	nodes.settle_to(26_000)
	assert_eq([_told(holder).gathered, holder.returns_ms], [10, 26_000 + LEG_MS])
	assert_eq(nodes.defences_of("a")[0].dropped, 15)
	assert_eq(nodes.find("meadow").left, 30.0)


## What is dropped is what whole numbers say: 25 of it were there, and 11 of the 11.01 are left.
func test_what_is_dropped_is_a_whole_number() -> void:
	are_all_allied = false
	var holder := _send("a", 6, 1000, 10.1)
	_send("b", 4, 26_000)
	nodes.settle_to(26_000)
	assert_eq([_told(holder).gathered, nodes.defences_of("a")[0].dropped], [11, 14])


## With a fifth more, the five that are left after two fights carry 30.
func test_who_is_left_still_carries_more() -> void:
	are_all_allied = false
	var holder := _send("a", 8, 1000, 20.0)
	_send("b", 2, 2000)
	_send("c", 1, 3000)
	nodes.settle_to(31_000)
	assert_eq([_told(holder).gathered, holder.returns_ms], [30, 31_000 + LEG_MS])
	assert_eq(holder.losses(), {"guard": 3})


## The first one by its id holds the node, whoever was sent first.
func test_goes_by_the_id_in_a_fight_at_the_same_moment() -> void:
	are_all_allied = false
	var second := _send("b", 5, 1000)
	var first := _send("a", 5, 1000)
	nodes.settle_to(1000)
	assert_eq([_told(first).outcome, _told(second).outcome], ["gathered", "fought"])
	assert_eq(second.fight.winner, "draw")


func test_a_march_without_a_base_fights_too() -> void:
	are_all_allied = false
	var holder := _send("a", 4, 1000)
	nodes.add("nobody's", "meadow", {"guard": 5}, 3000)
	nodes.settle_to(3000)
	assert_eq(
		[_told(holder).losses(), nodes.find("meadow").occupied_by()], [{"guard": 4}, "nobody's"]
	)
	nodes.settle_to(8000)
	assert_eq([nodes.find("meadow").left, nodes.find("meadow").occupied_by()], [35.0, ""])


func test_a_node_is_emptied_under_a_march() -> void:
	var march := _send("a", 9, 1000)
	nodes.empty("meadow", 8000, 4000)
	assert_eq([_told(march).outcome, march.gathered], [FakeMarch.GATHERED, 3])
	var early := _send("b", 1, 7999)
	var late := _send("c", 1, 8000)
	nodes.settle_to(8000)
	assert_eq([_told(early).outcome, _told(late).outcome], [FakeMarch.NO_TARGET, ""])
	assert_eq(nodes.find("meadow").left, 40.0)


func _make_nodes() -> FakeNodes:
	return FakeNodes.new(
		pack, are_allied, func(base_id: String) -> Dictionary: return {"name": base_id}
	)


func _send(id: String, guards: int, arrives_ms: int, load_percent: float = 0.0) -> FakeMarch:
	var node := pack.map.nodes["meadow"]
	var march := FakeMarch.to_node(node, {"guard": guards})
	march.id = id
	march.started_ms = arrives_ms - LEG_MS
	march.arrives_ms = arrives_ms
	march.gathering = Gathering.of(pack, node, march.army, [])
	march.gathering.load_percent = load_percent
	march.gathering = march.gathering.with_army(pack, march.army)
	nodes.expect(march, "base %s" % id)
	return march


func _told(march: FakeMarch) -> FakeMarch:
	nodes.tell(march)
	return march
