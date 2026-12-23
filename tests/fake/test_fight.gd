extends GutTest
## Every number here is what the engine's `resolveCombat` gives for the same armies.

const CombatModifier := preload("res://addons/4x_client/pack/combat_modifier.gd")
const Fight := preload("res://addons/4x_client/fake/fight.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

var pack: Pack


func before_all() -> void:
	var units := [
		_unit("spear", {"hp": 12, "atk": 5, "def": 20, "speed": 1}, "foot"),
		_unit("rider", {"hp": 30, "atk": 9, "def": 10, "speed": 3}, "horse"),
		_unit("bow", {"hp": 7, "atk": 8, "speed": 1}, "far"),
		_unit("wall", {"hp": 500, "atk": 0, "def": 300}),
		_unit("mob", {"hp": 10, "atk": 10}),
	]
	var damage := {"foot": {"horse": 1.5}, "horse": {"far": 1.75, "foot": 0.8}}
	var kinds := {"resources": [], "buildings": [], "units": units, "classDamage": damage}
	pack = Pack.new(PackInMemory.new(kinds))


func test_the_pack_is_fine() -> void:
	assert_eq(pack.problems, [])


func test_one_of_each_side() -> void:
	_expect(Fight.between(pack, {"mob": 1}, {"mob": 1}), "draw", 1, {"mob": 1}, {"mob": 1})


func test_units_that_are_only_damaged_stay() -> void:
	var fight := Fight.between(pack, {"spear": 40, "bow": 25}, {"rider": 20})
	_expect(fight, "attacker", 3, {"spear": 11, "bow": 16}, {"rider": 20})


func test_some_units_are_good_against_others() -> void:
	var fight := Fight.between(pack, {"rider": 20}, {"bow": 60})
	_expect(fight, "attacker", 2, {"rider": 3}, {"bow": 60})


func test_everybody_against_everybody() -> void:
	var fight := Fight.between(
		pack, {"spear": 120, "rider": 35, "bow": 80}, {"spear": 90, "rider": 50, "bow": 77}
	)
	var defender_losses := {"spear": 83, "rider": 49, "bow": 75}
	_expect(fight, "defender", 8, {"spear": 120, "rider": 35, "bow": 80}, defender_losses)


func test_ends_in_a_draw_when_nobody_falls() -> void:
	_expect(Fight.between(pack, {"mob": 3}, {"wall": 2}), "draw", 20, {"mob": 0}, {"wall": 0})


func test_what_makes_an_army_stronger_adds_up() -> void:
	var modifiers := _modifiers(
		[
			{"stat": "atk", "percent": 10},
			{"stat": "atk", "percent": 15.5, "when": "attacking"},
			{"stat": "hp", "percent": 20, "class": "foot"},
		]
	)
	var fight := Fight.between(pack, {"spear": 40, "bow": 25}, {"rider": 20}, modifiers)
	_expect(fight, "attacker", 2, {"spear": 8, "bow": 12}, {"rider": 20})


func test_what_is_for_other_fights_or_other_units_does_not_count() -> void:
	var modifiers := _modifiers(
		[
			{"stat": "atk", "percent": 50, "when": "defending"},
			{"stat": "atk", "percent": 50, "when": "rallying"},
			{"stat": "hp", "percent": 50, "class": "horse"},
		]
	)
	var fight := Fight.between(pack, {"spear": 40, "bow": 25}, {"rider": 20}, modifiers)
	_expect(fight, "attacker", 3, {"spear": 11, "bow": 16}, {"rider": 20})


func test_defenders_have_modifiers_of_their_own() -> void:
	var modifiers := _modifiers(
		[
			{"stat": "def", "percent": 30, "when": "defending"},
			{"stat": "atk", "percent": 90, "when": "attacking"},
		]
	)
	var fight := Fight.between(pack, {"spear": 40, "bow": 25}, {"rider": 20}, [], modifiers)
	_expect(fight, "attacker", 3, {"spear": 12, "bow": 16}, {"rider": 20})


func test_who_falls_before_their_turn_does_not_strike() -> void:
	var faster := _modifiers([{"stat": "speed", "percent": 50}])
	var fight := Fight.between(pack, {"bow": 30}, {"spear": 20}, faster)
	_expect(fight, "attacker", 2, {"bow": 2}, {"spear": 20})


func test_nothing_gets_below_zero() -> void:
	var weaker := _modifiers([{"stat": "atk", "percent": -150}])
	var fight := Fight.between(pack, {"mob": 4}, {"mob": 2}, weaker)
	_expect(fight, "defender", 2, {"mob": 4}, {"mob": 0})


func _expect(
	fight: Fight,
	winner: String,
	rounds: int,
	attacker_losses: Dictionary,
	defender_losses: Dictionary
) -> void:
	assert_eq([fight.winner, fight.rounds], [winner, rounds])
	assert_eq(fight.attacker_losses, attacker_losses)
	assert_eq(fight.defender_losses, defender_losses)


func _unit(id: String, stats: Dictionary, unit_class: Variant = null) -> Dictionary:
	return {"id": id, "trainSeconds": 1, "trainedIn": "hall", "class": unit_class, "stats": stats}


func _modifiers(entries: Array) -> Array[CombatModifier]:
	return CombatModifier.all_of(JsonRecord.of({"modifiers": entries}, "", []))
