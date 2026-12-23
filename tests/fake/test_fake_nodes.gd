extends GutTest
## Who gathers at the nodes of the fake server, and in which order. The meadow has 40, one a second.

const FakeMarch := preload("res://addons/4x_client/fake/fake_march.gd")
const FakeNodes := preload("res://addons/4x_client/fake/fake_nodes.gd")
const Gathering := preload("res://addons/4x_client/march/gathering.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const LEG_MS := 2000

var pack: Pack
var nodes: FakeNodes


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))
	nodes = FakeNodes.new(pack)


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
		nodes = FakeNodes.new(pack)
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
	assert_eq(_told(late).outcome, FakeMarch.OCCUPIED, "there is no fight")


func test_a_node_is_emptied_under_a_march() -> void:
	var march := _send("a", 9, 1000)
	nodes.empty("meadow", 8000, 4000)
	assert_eq([_told(march).outcome, march.gathered], [FakeMarch.GATHERED, 3])
	var early := _send("b", 1, 7999)
	var late := _send("c", 1, 8000)
	nodes.settle_to(8000)
	assert_eq([_told(early).outcome, _told(late).outcome], [FakeMarch.NO_TARGET, ""])
	assert_eq(nodes.find("meadow").left, 40.0)


func _send(id: String, guards: int, arrives_ms: int) -> FakeMarch:
	var node := pack.map.nodes["meadow"]
	var march := FakeMarch.to_node(node, {"guard": guards})
	march.id = id
	march.started_ms = arrives_ms - LEG_MS
	march.arrives_ms = arrives_ms
	march.gathering = Gathering.of(pack, node, march.army, [])
	nodes.expect(march, "base %s" % id)
	return march


func _told(march: FakeMarch) -> FakeMarch:
	nodes.tell(march)
	return march
