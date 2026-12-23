extends GutTest
## What facts are worth, by the rules of a pack.

const Fact := preload("res://addons/4x_client/fake/fact.gd")
const FactRule := preload("res://addons/4x_client/pack/fact_rule.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")

var training := Fact.new("unit.trained", 0, {"unitId": "guard", "count": 5})


func test_only_facts_of_its_kind_count() -> void:
	assert_eq(_points({"on": "unit.trained", "points": 3}), 3)
	assert_eq(_points({"on": "item.used", "points": 3}), 0)


func test_a_value_has_to_be_the_same() -> void:
	assert_eq(_points_where({"unitId": "guard"}), 1)
	assert_eq(_points_where({"unitId": "archer"}), 0)
	assert_eq(_points_where({"count": 5}), 1)
	assert_eq(_points_where({"count": 4}), 0)


func test_one_of_several_values_is_enough() -> void:
	assert_eq(_points_where({"unitId": ["archer", "guard"]}), 1)
	assert_eq(_points_where({"unitId": ["archer", "carrier"]}), 0)
	assert_eq(_points_where({"count": [1, 5]}), 1)


func test_a_range_includes_its_ends() -> void:
	assert_eq(_points_where({"count": {"min": 5}}), 1)
	assert_eq(_points_where({"count": {"min": 6}}), 0)
	assert_eq(_points_where({"count": {"max": 5}}), 1)
	assert_eq(_points_where({"count": {"max": 4}}), 0)
	assert_eq(_points_where({"count": {"min": 1, "max": 9}}), 1)
	assert_eq(_points_where({"count": {}}), 1)


func test_everything_it_asks_for_has_to_fit() -> void:
	assert_eq(_points_where({"unitId": "guard", "count": {"min": 5}}), 1)
	assert_eq(_points_where({"unitId": "guard", "count": {"min": 6}}), 0)
	assert_eq(_points_where({"unitId": "archer", "count": {"min": 5}}), 0)


## Each fact is rounded down by itself.
func test_points_can_go_by_how_much_it_was() -> void:
	assert_eq(_points_per({"per": "count", "points": 2}), 10)
	assert_eq(_points_per({"per": "count", "each": 2, "points": 3}), 6)
	assert_eq(_points_per({"per": "count", "each": 2.5, "points": 1}), 2)
	assert_eq(_points_per({"per": "count", "each": 6, "points": 1}), 0)


func _points_where(where: Dictionary) -> int:
	return _points({"on": "unit.trained", "where": where, "points": 1})


func _points_per(points: Dictionary) -> int:
	return _points({"on": "unit.trained", "points": points})


## The rule comes from JSON, where every number is a float.
func _points(rule: Dictionary) -> int:
	var problems: Array[String] = []
	var parsed: Variant = JSON.parse_string(JSON.stringify(rule))
	var made := FactRule.new(JsonRecord.of(parsed, "", problems))
	assert_eq(problems, [])
	return training.points_by(made)
