extends RefCounted
## A march of a base on the fake server.

const FakeMarch := preload("fake_march.gd")
const Fight := preload("fight.gd")
const Gathering := preload("../march/gathering.gd")
const IsoTime := preload("../shared/iso_time.gd")
const NodeDefinition := preload("../pack/node_definition.gd")
const SpawnDefinition := preload("../pack/spawn_definition.gd")
const Uuid := preload("../shared/uuid.gd")

const NO_TARGET := "no-target"
const OCCUPIED := "occupied"
const GATHERED := "gathered"
const RECALLED := "recalled"
const FOUGHT := "fought"

var id := Uuid.random()
## Where it goes. One of the two is null.
var spawn: SpawnDefinition
var node: NodeDefinition
var army: Dictionary[String, int] = {}
## What makes the army stronger. It is taken when the march leaves.
var modifiers: Array[FourXModifier]
## The same for how it gathers. Null for a march to a hostile army.
var gathering: Gathering
var started_ms: int
var arrives_ms: int
## Until a march has left its node, this is as if it did so when the node lets it go.
var returns_ms: int
## `FOUGHT`, `GATHERED`, `OCCUPIED`, `NO_TARGET` or `RECALLED`. Empty until it is known.
var outcome := ""
## The fight with the hostile army, or the one in which it didn't get its node. Null without one.
var fight: Fight
## What it took from its node.
var gathered := 0
## Whom it lost when it got the node and while it had it.
var lost_at_node: Dictionary[String, int] = {}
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


static func to_node(target: NodeDefinition, units: Dictionary[String, int]) -> FakeMarch:
	var made := FakeMarch.new(null, units)
	made.node = target
	return made


func copy() -> FakeMarch:
	var made := FakeMarch.new(spawn, army)
	made.id = id
	made.node = node
	made.modifiers = modifiers
	made.gathering = gathering
	made.started_ms = started_ms
	made.arrives_ms = arrives_ms
	made.returns_ms = returns_ms
	made.outcome = outcome
	made.fight = fight
	made.gathered = gathered
	made.lost_at_node = lost_at_node
	made.is_home = is_home
	return made


func tile() -> Vector2i:
	return node.tile if node else spawn.tile


## What it took from its node, by the id of the resource. Empty when that is nothing.
func haul() -> Dictionary[String, float]:
	var amounts: Dictionary[String, float] = {}
	if gathered > 0:
		amounts[node.resource_id] = gathered
	return amounts


func is_gathering(now_ms: int) -> bool:
	return node != null and not outcome and now_ms >= arrives_ms


func has_won() -> bool:
	return fight != null and fight.winner == Fight.ATTACKER


## The units that fell. Empty when it didn't fight.
func losses() -> Dictionary[String, int]:
	return fight.attacker_losses if fight else lost_at_node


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
	elif is_gathering(now_ms):
		phase = FourXMarch.GATHERING
	elif now_ms < returns_ms:
		phase = FourXMarch.RETURNING

	var view := {
		"id": id,
		"target": {"x": tile().x, "y": tile().y},
		"army": army,
		"phase": phase,
		"startedAt": IsoTime.from_unix_ms(started_ms),
		"arrivesAt": IsoTime.from_unix_ms(arrives_ms),
		"returnsAt": IsoTime.from_unix_ms(returns_ms),
		"result": _result_to_view(),
	}
	return view.merged(_target_to_view())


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
		"result": _result_to_view(),
		"reward": reward,
	}
	report.merge(_target_to_view())
	if not admitted.is_empty():
		report["wounded"] = admitted
	return report


## The engine has null for what the march doesn't go to.
func _target_to_view() -> Dictionary:
	var target := {
		"spawnId": null, "encounterId": null, "level": null, "targetBaseId": null, "nodeId": null
	}
	if node:
		target["nodeId"] = node.id
	else:
		target.merge(
			{"spawnId": spawn.id, "encounterId": spawn.encounter_id, "level": spawn.level}, true
		)
	return target


func _result_to_view() -> Variant:
	if not outcome:
		return null
	if outcome == GATHERED:
		return {"outcome": outcome, "gathered": haul(), "losses": lost_at_node}
	return fight.to_view() if fight else {"outcome": outcome}
