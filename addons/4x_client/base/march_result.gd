extends RefCounted
## How a march went, as the server writes it in the base and in a report.

const JsonRecord := preload("../shared/json_record.gd")
const MarchResult := preload("march_result.gd")

const OUTCOMES_BY_WINNER := {
	"attacker": FourXMarch.WON, "defender": FourXMarch.LOST, "draw": FourXMarch.DRAW
}

## One of the outcomes of a [FourXMarch].
var outcome := ""
## What it took from a node, by the id of the resource. Empty when that is nothing.
var gathered: Dictionary[String, int] = {}
## The units that fell, by their id: those of the march, and those it fought.
var losses: Dictionary[String, int] = {}
var enemy_losses: Dictionary[String, int] = {}


static func of(entry: JsonRecord) -> MarchResult:
	var result := MarchResult.new()
	# Only a fight has a winner.
	if not entry.has("winner"):
		result.outcome = entry.text("outcome")
		result.gathered = entry.whole_numbers("gathered", {})
		result.losses = _fallen(entry.whole_numbers("losses", {}))
		return result

	result.outcome = OUTCOMES_BY_WINNER.get(entry.text("winner"), "")
	result.losses = _fallen(entry.whole_numbers("attackerLosses"))
	result.enemy_losses = _fallen(entry.whole_numbers("defenderLosses", {}))
	return result


## Without the units of which none fell.
static func _fallen(counts: Dictionary[String, int]) -> Dictionary[String, int]:
	var fallen: Dictionary[String, int] = {}
	for unit_id: String in counts:
		if counts[unit_id] > 0:
			fallen[unit_id] = counts[unit_id]
	return fallen
