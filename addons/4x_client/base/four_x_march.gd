class_name FourXMarch
extends RefCounted
## Units that the base has sent somewhere: they walk there, fight or gather, and come home. This is
## what the march was like when you asked, so ask [method FourXMarches.all] again for what it is
## like later. It is only to be read: a change can end up in what the client knows, or in the
## content pack.

## It is on its way to its target.
const OUTBOUND := "outbound"
## It is at a place to gather from, and takes what it can carry.
const GATHERING := "gathering"
## It is on its way home.
const RETURNING := "returning"
## Its units and what they carry are back in the base.
const HOME := "done"

## It beat the army there.
const WON := "won"
const LOST := "lost"
## Neither side beat the other. The army is still there. At a node, whoever was there first keeps
## it.
const DRAW := "draw"
## It was at its node, and has left it with what it gathered. That can be nothing, such as when
## another player's march has beaten it.
const GATHERED := "gathered"
## Another march of the player, or one of an ally, was gathering at its node. So it didn't gather.
const OCCUPIED := "occupied"
## Nobody was there any more, so nobody fought. Or its node was empty.
const NO_TARGET := "no-target"
## It was called back before it arrived.
const RECALLED := "recalled"

const JsonRecord := preload("../shared/json_record.gd")
const MarchResult := preload("march_result.gd")

## The server's id.
var id: String
## The units it left with, by their id, also when some of them fell since.
var army: Dictionary[String, int] = {}
## The hostile army it goes to: the id of the place in the content pack, and which army stood there
## when it left. Empty for a march to a node.
var spawn_id: String
var encounter_id: String
var level: int
## The node it goes to, a [member FourXMapNode.id], and what there is to gather. Empty for a march
## to a hostile army.
var node_id: String
var resource_id: String
var tile: Vector2i

## [constant OUTBOUND], [constant GATHERING], [constant RETURNING] or [constant HOME]. One that
## should be back stays [constant RETURNING] until the client has read the base that has its units.
## One that has reached a node stays [constant OUTBOUND] until the server has said whether it could
## start: a moment, or until there is a connection.
var phase: String
## [constant WON], [constant LOST], [constant DRAW], [constant GATHERED], [constant OCCUPIED],
## [constant NO_TARGET] or [constant RECALLED]. Empty while it isn't known, as long as the march
## gathers, and for good if the server forgot the march before the client could read what became of
## it.
var outcome: String
## The units it lost, by their id. When it lost all, which is when this is the same as
## [member army], nobody is on the way home. While a march gathers this is empty, also when it had
## to fight for the node, because the server only says it once the march has left. Some of them may
## only be wounded. That is decided when the march is home, and only its report says who:
## [member FourXMarchReport.wounded], or for a march to a node
## [code]wounded[/code] in the [member FourXReport.payload].
var losses: Dictionary[String, int] = {}
## What it carries home: after a win what the content pack promises, and from a node what it
## gathered. A full store takes less.
var reward := FourXReward.new()

## When it left, reaches its target and is home, by the server's clock in Unix milliseconds. For one
## that was called back on its way, [member arrives_ms] is when it turned around. For one to a node,
## [member returns_ms] leaves out the time to gather until it is there, and is the latest moment
## while it gathers.
var started_ms: int
var arrives_ms: int
var returns_ms: int
## When it sets off for home. That is [member arrives_ms], but for one that gathers.
var leaves_ms: int:
	get:
		return returns_ms - (arrives_ms - started_ms)


## A march as the base view has it. What it won or can gather isn't there.
static func of(entry: JsonRecord) -> FourXMarch:
	var march := FourXMarch.new()
	march.id = entry.text("id")
	march.army = entry.whole_numbers("army")
	if entry.has("nodeId"):
		march.node_id = entry.text("nodeId")
	else:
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
		var result := MarchResult.of(entry.record("result"))
		march.outcome = result.outcome
		march.losses = result.losses
		march.reward.resources = result.gathered
	return march


## Whether it has reached its target, as far as the server has said so.
func has_arrived() -> bool:
	return phase == GATHERING or outcome not in ["", RECALLED]


## The same march at a later moment, on the server's clock.
func seen_at(now_ms: int) -> FourXMarch:
	var seen := FourXMarch.new()
	seen.id = id
	seen.army = army
	seen.spawn_id = spawn_id
	seen.encounter_id = encounter_id
	seen.level = level
	seen.node_id = node_id
	seen.resource_id = resource_id
	seen.tile = tile
	seen.phase = RETURNING if _has_turned_by(now_ms) else phase
	seen.outcome = outcome
	seen.losses = losses
	seen.reward = reward
	seen.started_ms = started_ms
	seen.arrives_ms = arrives_ms
	seen.returns_ms = returns_ms
	return seen


## Whether it set off for home since the server's answer. Of one on its way to a node only the
## server knows that.
func _has_turned_by(now_ms: int) -> bool:
	if phase == OUTBOUND:
		return not node_id and now_ms >= arrives_ms
	return phase == GATHERING and now_ms >= leaves_ms
