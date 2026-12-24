extends GutTest

const ArmyRules := preload("res://addons/4x_client/march/army_rules.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

var pack: Pack


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content"))


func test_nothing_is_missing_for_units_that_fight() -> void:
	assert_eq(_missing({"guard": 1, "carrier": 1_000_000}), [])


## Only a march needs somebody.
func test_nobody_is_fine() -> void:
	assert_eq(_missing({}), [])


## The engine looks at one unit after the other, and at each in this order.
func test_lists_everything_in_the_order_of_the_server() -> void:
	assert_eq(
		_missing({"zebra": 0, "guard": -2, "archer": 0, "dragon": 1}),
		[
			["INVALID_COUNT", "archer", 0],
			["UNIT_CANNOT_FIGHT", "archer", 0],
			["UNKNOWN_UNIT", "dragon", 0],
			["INVALID_COUNT", "guard", -2],
			["UNKNOWN_UNIT", "zebra", 0],
		]
	)


func _missing(army: Dictionary[String, int]) -> Array:
	return ArmyRules.missing(pack, army).map(
		func(entry: FourXMissing) -> Array: return [entry.reason, entry.id, entry.needed]
	)
