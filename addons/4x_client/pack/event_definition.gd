extends RefCounted
## An event of the content pack. When it runs isn't in the pack. Only the fake server goes by it: a
## client shows what the server says about its events.

const EventDefinition := preload("event_definition.gd")
const FactRule := preload("fact_rule.gd")
const JsonRecord := preload("../shared/json_record.gd")
const PackSource := preload("pack_source.gd")
const Requirement := preload("requirement.gd")

const FULL_WEIGHT := 1.0

var id: String
## How long it runs when nobody says otherwise.
var duration_seconds: int
## How long after its end the rewards can still be claimed.
var claim_seconds: int
## How long after its end its ranking is due to be final.
var settle_seconds: int
## Nothing scores before a base has all of this.
var requires: Array[Requirement]
var scores: Array[Score] = []
var tiers: Array[Tier] = []
## What the places in its final ranking win, without those of alliances.
var places: Array[Places] = []
## How many days such a prize can be claimed, or 0 for good.
var prize_days: int


## What scores for the player, and what those points are multiplied by.
class Score:
	extends RefCounted
	var rule: FactRule
	var weight: float


class Tier:
	extends RefCounted
	var points: int
	var reward: FourXReward


## The places from one to another, both included.
class Places:
	extends RefCounted
	var from: int
	var to: int
	var reward: FourXReward


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	duration_seconds = entry.whole_number("durationSeconds")
	claim_seconds = entry.whole_number("claimSeconds", 0)
	settle_seconds = entry.whole_number("settleSeconds", 0)
	requires = Requirement.all_of(entry.records("requires", []))

	var usual_weight := _weight_in(entry, FULL_WEIGHT)
	for listed: JsonRecord in entry.records("rules"):
		var score := Score.new()
		score.rule = FactRule.new(listed)
		score.weight = _weight_in(listed, usual_weight)
		scores.append(score)
	for listed: JsonRecord in entry.records("tiers", []):
		var tier := Tier.new()
		tier.points = listed.whole_number("points")
		tier.reward = FourXReward.of(listed.record("reward"))
		tiers.append(tier)
	prize_days = entry.whole_number("prizeExpiresDays", 0)
	for listed: JsonRecord in entry.record("rankRewards", {}).records("personal", []):
		var rewarded := Places.new()
		rewarded.from = listed.whole_number("from")
		rewarded.to = listed.whole_number("to")
		rewarded.reward = FourXReward.of(listed.record("reward"))
		places.append(rewarded)


## Every event of a pack, in its order. A pack without events has none.
static func all_in(source: PackSource, problems: Array[String]) -> Array[EventDefinition]:
	var kinds := {"events": source.read_kind("events", problems)}
	var events: Array[EventDefinition] = []
	for entry: JsonRecord in JsonRecord.of(kinds, "", problems).records("events", []):
		events.append(EventDefinition.new(entry))
	return events


## What this place wins, or null.
func reward_for(rank: int) -> FourXReward:
	for rewarded: Places in places:
		if rank >= rewarded.from and rank <= rewarded.to:
			return rewarded.reward

	return null


## The weight for the player's own points. An event has others for alliances and worlds.
static func _weight_in(entry: JsonRecord, if_missing: float) -> float:
	return entry.record("scopes", {}).number("personal", if_missing)
