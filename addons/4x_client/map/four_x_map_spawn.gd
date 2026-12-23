class_name FourXMapSpawn
extends RefCounted
## A place on the map where a hostile army stands. Once it is beaten it is gone for a while. This is
## what it was like when you asked, so ask [method FourXMap.spawns_in] again for what it is like
## later. It is only to be read: a change can end up in the content pack.

const EncounterDefinition := preload("../pack/encounter_definition.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Pack := preload("../pack/pack.gd")

const MS_PER_SECOND := 1000.0

## The content pack's id of the place.
var id: String
var tile: Vector2i
## Which army it is, by the content pack's id, and how strong.
var encounter_id: String
var level: int
## The units that defend it, by their id.
var army: Dictionary[String, int] = {}
## What a march gets for a win, as the content pack promises it. A full store takes less. The add-on
## doesn't tell yet what a rally gets.
var reward := FourXReward.new()
## Whether it is too strong for one player, so that only a rally can fight it. A march against it is
## refused.
var is_rally_only: bool
## False while the army is beaten and not back yet.
var is_there: bool
## How long until it is back. 0 while it is there.
var seconds_until_back: float

## When it is back, by the server's clock in Unix milliseconds. 0 while it is there.
var _back_ms := 0


## The army and the reward are in the pack, and the rest in the server's answer.
static func of(entry: JsonRecord, pack: Pack) -> FourXMapSpawn:
	var spawn := FourXMapSpawn.new()
	spawn.id = entry.text("id")
	spawn.tile = Vector2i(entry.whole_number("x"), entry.whole_number("y"))
	spawn.encounter_id = entry.text("encounterId")
	spawn.level = entry.whole_number("level")
	spawn.is_there = entry.flag("up")
	if entry.has("respawnsAt"):
		spawn._back_ms = entry.moment_ms("respawnsAt")

	var encounter: EncounterDefinition = pack.encounters.get(spawn.encounter_id)
	var definition := encounter.find_level(spawn.level) if encounter else null
	if definition:
		spawn.army = definition.army
		spawn.reward = definition.reward
		spawn.is_rally_only = definition.is_rally_only
	return spawn


## The same place at a later moment, on the server's clock.
func seen_at(now_ms: int) -> FourXMapSpawn:
	if is_there:
		return self

	var seen := FourXMapSpawn.new()
	seen.id = id
	seen.tile = tile
	seen.encounter_id = encounter_id
	seen.level = level
	seen.army = army
	seen.reward = reward
	seen.is_rally_only = is_rally_only
	seen.is_there = now_ms >= _back_ms
	seen.seconds_until_back = maxi(0, _back_ms - now_ms) / MS_PER_SECOND
	return seen
