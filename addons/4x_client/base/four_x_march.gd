class_name FourXMarch
extends RefCounted
## Units that the base has sent somewhere: they walk there, fight, and come home. This is what the
## march was like when you asked, so ask [method FourXMarches.all] again for what it is like later.
## It is only to be read: a change can end up in what the client knows, or in the content pack.

## It is on its way to its target.
const OUTBOUND := "outbound"
## It is on its way home.
const RETURNING := "returning"
## Its units and what they carry are back in the base.
const HOME := "done"

## It beat the army there.
const WON := "won"
const LOST := "lost"
## Neither side beat the other. The army is still there.
const DRAW := "draw"
## Nobody was there any more, so nobody fought.
const NO_TARGET := "no-target"
## It was called back before it arrived.
const RECALLED := "recalled"

const JsonRecord := preload("../shared/json_record.gd")

const OUTCOMES_BY_WINNER := {"attacker": WON, "defender": LOST, "draw": DRAW}

## The server's id.
var id: String
## The units it left with, by their id.
var army: Dictionary[String, int] = {}
## The place it goes to, by the content pack's id, and the army that stood there when it left.
var spawn_id: String
var encounter_id: String
var level: int
var tile: Vector2i

## [constant OUTBOUND], [constant RETURNING] or [constant HOME]. One that should be back stays
## [constant RETURNING] until the client has read the base that has its units.
var phase: String
## [constant WON], [constant LOST], [constant DRAW], [constant NO_TARGET] or [constant RECALLED].
## Empty while it isn't known, and for good if the server forgot the march before the client could
## read what became of it.
var outcome: String
## The units it lost, by their id. When it lost all, nobody is on the way home.
var losses: Dictionary[String, int] = {}
## What it carries home from a win, as the content pack promises it. A full store takes less.
var reward := FourXReward.new()

## When it left, reaches its target and is home, by the server's clock in Unix milliseconds. For one
## that was called back, [member arrives_ms] is when it turned around.
var started_ms: int
var arrives_ms: int
var returns_ms: int


## A march as the base view has it. What it carries isn't there.
static func of(entry: JsonRecord) -> FourXMarch:
	var march := FourXMarch.new()
	march.id = entry.text("id")
	march.army = entry.whole_numbers("army")
	march.spawn_id = entry.text("spawnId")
	march.encounter_id = entry.text("encounterId")
	march.level = entry.whole_number("level")
	var target := entry.record("target")
	march.tile = Vector2i(target.whole_number("x"), target.whole_number("y"))
	march.phase = entry.text("phase")
	march.started_ms = entry.moment_ms("startedAt")
	march.arrives_ms = entry.moment_ms("arrivesAt")
	march.returns_ms = entry.moment_ms("returnsAt")
	if entry.has("result"):
		march._read_result(entry.record("result"))
	return march


## Whether it has reached its target, as far as the server has said so.
func has_arrived() -> bool:
	return outcome not in ["", RECALLED]


## The same march at a later moment, on the server's clock.
func seen_at(now_ms: int) -> FourXMarch:
	var seen := FourXMarch.new()
	seen.id = id
	seen.army = army
	seen.spawn_id = spawn_id
	seen.encounter_id = encounter_id
	seen.level = level
	seen.tile = tile
	seen.phase = RETURNING if phase == OUTBOUND and now_ms >= arrives_ms else phase
	seen.outcome = outcome
	seen.losses = losses
	seen.reward = reward
	seen.started_ms = started_ms
	seen.arrives_ms = arrives_ms
	seen.returns_ms = returns_ms
	return seen


func _read_result(result: JsonRecord) -> void:
	# Only a fight has a winner.
	if not result.has("winner"):
		outcome = result.text("outcome")
		return

	outcome = OUTCOMES_BY_WINNER.get(result.text("winner"), "")
	var lost := result.whole_numbers("attackerLosses")
	for unit_id: String in lost:
		if lost[unit_id] > 0:
			losses[unit_id] = lost[unit_id]
