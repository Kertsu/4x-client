extends RefCounted
## Base views as the engine sends them, with only what a test cares about filled in.

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")

## When a view is from, unless a test says otherwise.
const AS_OF_MS := 1_800_000_000_000

const EMPTY := {
	"id": "base-1",
	"asOf": "2027-01-15T08:00:00.000Z",
	"homeWorldId": "world-1",
	"mapWorldId": "world-1",
	"position": {"x": 4, "y": 6},
	"size": 2,
	"role": null,
	"resources": {},
	"buildings": {},
	"buildQueue": [],
	"trainingQueue": [],
	"healQueue": [],
	"researchQueue": [],
	"units": {},
	"wounded": {},
	"hospitalCapacity": 0,
	"items": {},
	"research": {},
	"perks": [],
	"queueLimits": {"build": 1, "training": 1, "research": 1},
	"marches": [],
	"formations": [{"army": {}, "defends": false}],
	"marchLimit": 1,
	"marchSize": null,
}


static func state(fields: Dictionary) -> BaseState:
	var problems: Array[String] = []
	var view := fields.merged(EMPTY)
	var made := BaseState.of(JsonRecord.of(view, "", problems))
	assert(problems.is_empty(), "\n".join(problems))
	return made


static func resource(amount: float, cap: Variant, per_hour: float) -> Dictionary:
	return {"amount": amount, "cap": cap, "perHour": per_hour}


static func build(
	id: String, building_id: String, level: int, seconds: float, slot: int = 0
) -> Dictionary:
	return {
		"id": id,
		"buildingId": building_id,
		"slot": slot,
		"targetLevel": level,
		"endsAt": IsoTime.from_unix_ms(AS_OF_MS + int(seconds * 1000)),
	}


static func research(id: String, research_id: String, level: int, seconds: float) -> Dictionary:
	return {
		"id": id,
		"researchId": research_id,
		"targetLevel": level,
		"endsAt": IsoTime.from_unix_ms(AS_OF_MS + int(seconds * 1000)),
	}


static func perk(item_id: String, started_seconds: float, seconds: float) -> Dictionary:
	return {
		"itemId": item_id,
		"startedAt": IsoTime.from_unix_ms(AS_OF_MS + int(started_seconds * 1000)),
		"endsAt": IsoTime.from_unix_ms(AS_OF_MS + int(seconds * 1000)),
	}


static func training(id: String, unit_id: String, count: int, seconds: float) -> Dictionary:
	return {
		"id": id,
		"unitId": unit_id,
		"count": count,
		"endsAt": IsoTime.from_unix_ms(AS_OF_MS + int(seconds * 1000)),
	}


## Two guards on their way to a spawn, or to somewhere else when that is empty. `outcome` is how it
## went, as the engine says it, or for a fight who won. What the phase is follows from the rest.
static func march(
	id: String, spawn_id: String, arrives: float, returns: float, outcome: String = ""
) -> Dictionary:
	var result: Variant = null
	if outcome in ["attacker", "defender", "draw"]:
		result = {"outcome": "fought", "winner": outcome, "attackerLosses": {"guard": 1}}
	elif outcome:
		result = {"outcome": outcome}
	var target: Variant = null
	if spawn_id:
		target = spawn_id
	return {
		"id": id,
		"spawnId": target,
		"encounterId": "wolves",
		"level": 1,
		"target": {"x": 0, "y": 0},
		"army": {"guard": 2},
		"phase": "outbound" if arrives > 0.0 else "returning" if returns > 0.0 else "done",
		"startedAt": IsoTime.from_unix_ms(AS_OF_MS - 60_000),
		"arrivesAt": IsoTime.from_unix_ms(AS_OF_MS + int(arrives * 1000)),
		"returnsAt": IsoTime.from_unix_ms(AS_OF_MS + int(returns * 1000)),
		"result": result,
	}


## Two guards on their way to a node two seconds away. They leave it at `leaves`, and `gathered` is
## how much food they have then. Until it is known, it is below 0. What the phase is follows from
## the rest.
static func node_march(
	id: String, node_id: String, arrives: float, leaves: float, gathered: int = -1
) -> Dictionary:
	var returns := leaves + 2.0
	var view := march(id, "", arrives, returns)
	view["nodeId"] = node_id
	view["encounterId"] = null
	view["level"] = null
	view["startedAt"] = IsoTime.from_unix_ms(AS_OF_MS + int((arrives - 2.0) * 1000))
	if gathered >= 0:
		view["result"] = {"outcome": "gathered", "gathered": {"food": gathered}, "losses": {}}
	elif arrives <= 0.0:
		view["phase"] = "gathering"
	return view
