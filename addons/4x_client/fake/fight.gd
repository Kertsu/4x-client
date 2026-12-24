extends RefCounted
## A fight between two armies, as the engine's `resolveCombat` decides it. There is no chance in it.
##
## Every sum here is worked out in the engine's order. Rounding depends on that order, and one unit
## more or less can depend on the rounding.

const Fight := preload("fight.gd")
const Pack := preload("../pack/pack.gd")
const UnitDefinition := preload("../pack/unit_definition.gd")

const ATTACKER := "attacker"
const DEFENDER := "defender"
const DRAW := "draw"

## A fight that isn't decided by then is a draw.
const MOST_ROUNDS := 20

## Damage is multiplied by this / (this + `def`).
const DEFENCE_SCALE := 100.0

## Hit points this close to 0 count as 0, so no rounding dust keeps a unit standing.
const DUST := 1e-9

## `ATTACKER`, `DEFENDER` or `DRAW`.
var winner: String
var rounds := 0
## How many of each unit of the army are lost, also 0 of one.
var attacker_losses: Dictionary[String, int]
var defender_losses: Dictionary[String, int]

var _pack: Pack


## All units of one kind in an army.
class Stack:
	extends RefCounted
	var unit_id: String
	var unit_class: String
	var count: int
	## Of one unit, with everything that makes it stronger.
	var hp: float
	var atk: float
	var def: float
	var speed: float
	## What all of them have left together.
	var hit_points: float

	## One that is only damaged still counts.
	func standing() -> int:
		return ceili(hit_points / hp - DUST)


## Armies are units and how many. The modifiers are all that a side has, also those that don't count
## in this fight.
static func between(
	pack: Pack,
	attackers: Dictionary[String, int],
	defenders: Dictionary[String, int],
	attacker_modifiers: Array[FourXModifier] = [],
	defender_modifiers: Array[FourXModifier] = []
) -> Fight:
	var fight := Fight.new()
	fight._pack = pack
	var attacking := fight._to_stacks(attackers, attacker_modifiers, FourXModifier.ATTACKING)
	var defending := fight._to_stacks(defenders, defender_modifiers, FourXModifier.DEFENDING)

	while fight.rounds < MOST_ROUNDS and _is_standing(attacking) and _is_standing(defending):
		fight._play_round(attacking, defending)
		fight.rounds += 1

	fight.winner = _winner_of(_is_standing(attacking), _is_standing(defending))
	fight.attacker_losses = _losses_of(attacking)
	fight.defender_losses = _losses_of(defending)
	return fight


## The engine's answer about it.
func to_view() -> Dictionary:
	return {
		"outcome": "fought",
		"winner": winner,
		"rounds": rounds,
		"attackerLosses": attacker_losses,
		"defenderLosses": defender_losses,
	}


func _to_stacks(
	army: Dictionary[String, int], modifiers: Array[FourXModifier], side: String
) -> Array[Stack]:
	var active := modifiers.filter(
		func(modifier: FourXModifier) -> bool: return modifier.when in [FourXModifier.ALWAYS, side]
	)

	var stacks: Array[Stack] = []
	for unit_id: String in army:
		var unit := _pack.units[unit_id]
		var stack := Stack.new()
		stack.unit_id = unit_id
		stack.unit_class = unit.unit_class
		stack.count = army[unit_id]
		stack.hp = _strength_of(unit, "hp", active)
		stack.atk = _strength_of(unit, "atk", active)
		stack.def = _strength_of(unit, "def", active)
		stack.speed = _strength_of(unit, "speed", active)
		stack.hit_points = stack.count * stack.hp
		stacks.append(stack)
	return stacks


static func _strength_of(
	unit: UnitDefinition, stat: String, modifiers: Array[FourXModifier]
) -> float:
	var percent := 0.0
	for modifier: FourXModifier in modifiers:
		if modifier.stat == stat and modifier.unit_class in ["", unit.unit_class]:
			percent += modifier.percent

	return maxf(0.0, unit.stats[stat] * (1.0 + percent / 100.0))


static func _is_standing(side: Array[Stack]) -> bool:
	return side.any(func(stack: Stack) -> bool: return stack.standing() > 0)


static func _winner_of(is_attacker_standing: bool, is_defender_standing: bool) -> String:
	if is_attacker_standing == is_defender_standing:
		return DRAW

	return ATTACKER if is_attacker_standing else DEFENDER


static func _losses_of(side: Array[Stack]) -> Dictionary[String, int]:
	var losses: Dictionary[String, int] = {}
	for stack: Stack in side:
		losses[stack.unit_id] = stack.count - stack.standing()
	return losses


## The fastest strike first. Those of the same speed strike at once, on both sides.
func _play_round(attacking: Array[Stack], defending: Array[Stack]) -> void:
	var speeds: Array[float] = []
	for stack: Stack in attacking + defending:
		if stack.speed not in speeds:
			speeds.append(stack.speed)
	speeds.sort()
	speeds.reverse()

	for speed: float in speeds:
		var is_striking := func(stack: Stack) -> bool: return stack.speed == speed
		var to_defenders := _damage_to(defending, attacking.filter(is_striking))
		var to_attackers := _damage_to(attacking, defending.filter(is_striking))
		_apply(to_defenders, defending)
		_apply(to_attackers, attacking)


## What each of `targets` takes. A striker's damage is split between them by the hit points that
## they have left.
func _damage_to(targets: Array[Stack], strikers: Array[Stack]) -> Array[float]:
	var all_hit_points := 0.0
	for target: Stack in targets:
		all_hit_points += target.hit_points

	var damage: Array[float] = []
	for target: Stack in targets:
		var dealt := 0.0
		if all_hit_points > 0.0:
			for striker: Stack in strikers:
				var share := striker.standing() * striker.atk * target.hit_points / all_hit_points
				dealt += share * _class_damage(striker, target)
		damage.append(dealt * (DEFENCE_SCALE / (DEFENCE_SCALE + target.def)))
	return damage


## 1 where the pack doesn't say anything else.
func _class_damage(striker: Stack, target: Stack) -> float:
	var against: Dictionary = _pack.class_damage.get(striker.unit_class, {})
	return against.get(target.unit_class, 1.0)


static func _apply(damage: Array[float], targets: Array[Stack]) -> void:
	for index: int in targets.size():
		var left := maxf(0.0, targets[index].hit_points - damage[index])
		targets[index].hit_points = left if left >= DUST else 0.0
