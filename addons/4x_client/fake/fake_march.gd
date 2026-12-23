extends RefCounted
## A march of a base on the fake server.

const FakeMarch := preload("fake_march.gd")
const Fight := preload("fight.gd")
const IsoTime := preload("../shared/iso_time.gd")
const SpawnDefinition := preload("../pack/spawn_definition.gd")
const Uuid := preload("../shared/uuid.gd")

const NO_TARGET := "no-target"
const RECALLED := "recalled"
const FOUGHT := "fought"

var id := Uuid.random()
var spawn: SpawnDefinition
var army: Dictionary[String, int] = {}
## What makes the army stronger. It is taken when the march leaves.
var modifiers: Array[FourXModifier]
var started_ms: int
var arrives_ms: int
var returns_ms: int
## `FOUGHT`, `NO_TARGET` or `RECALLED`. Empty until it is known.
var outcome := ""
## Null for a march that didn't fight.
var fight: Fight
var is_home := false


func _init(target: SpawnDefinition, units: Dictionary[String, int]) -> void:
	spawn = target
	# The engine's database puts them in this order, and a fight adds up in it.
	var unit_ids := units.keys()
	unit_ids.sort_custom(
		func(left: String, right: String) -> bool:
			return (
				left < right if left.length() == right.length() else left.length() < right.length()
			)
	)
	for unit_id: String in unit_ids:
		army[unit_id] = units[unit_id]


func copy() -> FakeMarch:
	var made := FakeMarch.new(spawn, army)
	made.id = id
	made.modifiers = modifiers
	made.started_ms = started_ms
	made.arrives_ms = arrives_ms
	made.returns_ms = returns_ms
	made.outcome = outcome
	made.fight = fight
	made.is_home = is_home
	return made


func has_won() -> bool:
	return fight != null and fight.winner == Fight.ATTACKER


## The units that fell. Empty when it didn't fight.
func losses() -> Dictionary[String, int]:
	var fallen: Dictionary[String, int] = {}
	return fight.attacker_losses if fight else fallen


## The units that are left of it.
func survivors() -> Dictionary[String, int]:
	var fallen := losses()
	var left: Dictionary[String, int] = {}
	for unit_id: String in army:
		left[unit_id] = army[unit_id] - fallen.get(unit_id, 0)
	return left


## The engine's answer about it, with the fields this client reads.
func to_view(now_ms: int) -> Dictionary:
	var phase := FourXMarch.HOME
	if now_ms < arrives_ms:
		phase = FourXMarch.OUTBOUND
	elif now_ms < returns_ms:
		phase = FourXMarch.RETURNING

	return {
		"id": id,
		"spawnId": spawn.id,
		"encounterId": spawn.encounter_id,
		"level": spawn.level,
		"target": {"x": spawn.tile.x, "y": spawn.tile.y},
		"army": army,
		"phase": phase,
		"startedAt": IsoTime.from_unix_ms(started_ms),
		"arrivesAt": IsoTime.from_unix_ms(arrives_ms),
		"returnsAt": IsoTime.from_unix_ms(returns_ms),
		"result": _result_to_view(),
	}


## The engine's report about it, once it is home. `added` is what the stores had room for, and
## `admitted` whom the hospital had room for.
func to_report(
	added: Dictionary[String, float],
	items: Dictionary[String, int],
	admitted: Dictionary[String, int]
) -> Dictionary:
	var reward := {}
	reward.merge(added)
	if not items.is_empty():
		reward["items"] = items

	var report := {
		"marchId": id,
		"spawnId": spawn.id,
		"encounterId": spawn.encounter_id,
		"level": spawn.level,
		"targetBaseId": null,
		"nodeId": null,
		"result": _result_to_view(),
		"reward": reward,
	}
	if not admitted.is_empty():
		report["wounded"] = admitted
	return report


func _result_to_view() -> Variant:
	if not outcome:
		return null
	if not fight:
		return {"outcome": outcome}

	return {
		"outcome": outcome,
		"winner": fight.winner,
		"rounds": fight.rounds,
		"attackerLosses": fight.attacker_losses,
		"defenderLosses": fight.defender_losses,
	}
