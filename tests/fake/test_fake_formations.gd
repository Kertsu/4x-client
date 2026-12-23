extends GutTest

const FakeFormations := preload("res://addons/4x_client/fake/fake_formations.gd")
const Formation := preload("res://addons/4x_client/base/formation.gd")

var formations: FakeFormations


func before_each() -> void:
	formations = FakeFormations.new()


func test_has_as_many_as_the_base_may_use() -> void:
	formations.set_army(2, {"guard": 1})
	assert_eq(_armies(2), [{}, {}])
	assert_eq(_armies(4), [{}, {}, {"guard": 1}, {}])


func test_saving_one_forgets_those_beyond() -> void:
	formations.set_army(2, {"guard": 1})
	formations.save(0, Formation.new({"guard": 2}, true), 2)
	assert_eq(_armies(3), [{"guard": 2}, {}, {}])


func test_an_army_that_is_put_in_leaves_alone_who_guards_the_base() -> void:
	formations.save(1, Formation.new({"guard": 2}, true), 2)
	formations.set_army(1, {"guard": 3})
	formations.set_army(0, {"guard": 3})
	assert_eq(
		formations.to_view(2),
		[{"army": {"guard": 3}, "defends": false}, {"army": {"guard": 3}, "defends": true}]
	)


func test_letting_one_guard_the_base_leaves_alone_its_army() -> void:
	formations.set_army(0, {"guard": 1})
	formations.set_defending(0, true)
	formations.set_defending(1, true)
	formations.set_defending(1, false)
	formations.set_defending(2, true)
	assert_eq(
		formations.to_view(3),
		[
			{"army": {"guard": 1}, "defends": true},
			{"army": {}, "defends": false},
			{"army": {}, "defends": true},
		]
	)


func test_a_copy_goes_its_own_way() -> void:
	formations.set_army(0, {"guard": 1})
	var copy := formations.copy()
	copy.set_defending(0, true)
	assert_eq(formations.to_view(1), [{"army": {"guard": 1}, "defends": false}])
	copy.set_army(0, {"guard": 2})
	copy.save(1, Formation.new({"guard": 3}), 2)
	assert_eq(_armies(2), [{"guard": 1}, {}])


func _armies(count: int) -> Array:
	return formations.to_view(count).map(func(entry: Dictionary) -> Dictionary: return entry.army)
