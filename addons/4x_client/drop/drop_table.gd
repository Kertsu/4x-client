extends "../part/part_state.gd"
## What the server says about one of its tables: the chances, or that it doesn't tell them.

const DropTable := preload("drop_table.gd")
const JsonRecord := preload("../shared/json_record.gd")

## The refusals that say how it is. After any other one, the table is read again.
const REFUSALS: Array[String] = ["ODDS_HIDDEN", "UNKNOWN_DROP"]

## Only an update of the server's pack changes a table, and nothing tells when that happens. So a
## screen that stays open asks again after this time.
const LIFE_MS := 300_000

## In the order of the table.
var chances: Array[FourXChance] = []
## Whether one of some entries comes up within so many rolls.
var has_guarantee := false
## Why there are no chances, by the engine's code. Empty when there are.
var refusal := ""


static func of(answer: JsonRecord, at_ms: int) -> DropTable:
	var table := DropTable.new()
	table.old_from_ms = at_ms + LIFE_MS
	table.has_guarantee = answer.has("guarantee")
	var guaranteed := answer.record("guarantee").list("entries") if table.has_guarantee else []
	for entry: JsonRecord in answer.records("entries"):
		var chance := FourXChance.new()
		chance.entry_id = entry.text("entryId")
		chance.percent = entry.number("chance")
		chance.reward = FourXReward.of(entry.record("reward"))
		chance.is_guaranteed = chance.entry_id in guaranteed
		table.chances.append(chance)
	return table


## Null for a refusal that says nothing about the table.
static func refused(code: String, at_ms: int) -> DropTable:
	if code not in REFUSALS:
		return null

	var table := DropTable.new()
	table.old_from_ms = at_ms + LIFE_MS
	table.refusal = code
	return table
