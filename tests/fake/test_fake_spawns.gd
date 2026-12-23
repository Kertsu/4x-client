extends GutTest
## Who fights the armies on the map of the fake server, and in which order.

const FakeMarch := preload("res://addons/4x_client/fake/fake_march.gd")
const FakeSpawns := preload("res://addons/4x_client/fake/fake_spawns.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const RESPAWN_MS := 60_000

var pack: Pack
var spawns: FakeSpawns


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))
	spawns = FakeSpawns.new(pack)


func test_goes_by_the_arrival_and_not_by_who_left_first() -> void:
	var late := _send("a", 4, 2000)
	var early := _send("b", 4, 1000)
	spawns.settle_to(5000)

	assert_eq([_outcome(early), _outcome(late)], [FakeMarch.FOUGHT, FakeMarch.NO_TARGET])


func test_goes_by_the_id_at_the_same_moment() -> void:
	var second := _send("b", 4, 1000)
	var first := _send("a", 4, 1000)
	spawns.settle_to(1000)

	assert_eq([_outcome(first), _outcome(second)], [FakeMarch.FOUGHT, FakeMarch.NO_TARGET])


func test_it_does_not_matter_when_somebody_looks() -> void:
	var first := _send("a", 4, 1000)
	spawns.settle_to(999)
	assert_eq(spawns.back_ms_of("den"), 0)
	spawns.settle_to(1000)
	var second := _send("b", 4, 1000 + RESPAWN_MS - 1)
	var third := _send("c", 4, 1000 + RESPAWN_MS)
	spawns.settle_to(500_000)

	assert_eq(_outcome(first), FakeMarch.FOUGHT)
	assert_eq(_outcome(second), FakeMarch.NO_TARGET)
	assert_eq(_outcome(third), FakeMarch.FOUGHT)
	assert_eq(spawns.back_ms_of("den"), 1000 + 2 * RESPAWN_MS, "from the arrival on")


func test_an_army_that_was_not_beaten_is_there_for_the_next() -> void:
	var draw := _send("a", 1, 1000)
	var win := _send("b", 4, 1001)
	spawns.settle_to(2000)

	assert_false(_told(draw).has_won())
	assert_true(_told(win).has_won())


func test_forgets_who_turned_around() -> void:
	_send("a", 4, 1000)
	var other := _send("b", 4, 2000)
	spawns.forget("a")
	spawns.settle_to(5000)

	assert_eq(_outcome(other), FakeMarch.FOUGHT)


## In the order in which the engine's database keeps them.
func test_an_army_is_in_the_order_of_the_engine() -> void:
	var march := FakeMarch.new(pack.map.spawns["den"], {"zebra": 1, "ant": 2, "bee": 3, "ox": 4})
	assert_eq(march.army.keys(), ["ox", "ant", "bee", "zebra"])


func _send(id: String, guards: int, arrives_ms: int) -> FakeMarch:
	var march := FakeMarch.new(pack.map.spawns["den"], {"guard": guards})
	march.id = id
	march.arrives_ms = arrives_ms
	spawns.expect(march)
	return march


func _outcome(march: FakeMarch) -> String:
	return _told(march).outcome


func _told(march: FakeMarch) -> FakeMarch:
	spawns.tell(march)
	return march
