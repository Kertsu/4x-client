class_name FourXMarchReport
extends FourXReport
## How a march against a hostile army went. It comes when the march is home, with the same id, and
## [member FourXReport.reward] is what it really brought: what the stores had room for by then.

## The march it is about, by its [member FourXMarch.id].
var march_id: String
## The place it went to, by the content pack's id, and the army that stood there when it left.
var spawn_id: String
var encounter_id: String
var level: int
## [constant FourXMarch.WON], [constant FourXMarch.LOST], [constant FourXMarch.DRAW],
## [constant FourXMarch.NO_TARGET] or [constant FourXMarch.RECALLED].
var outcome: String
## The units the march lost, by their id, dead and wounded alike. Empty when it lost none, or didn't
## fight.
var losses: Dictionary[String, int] = {}
## Those of [member losses] who are only wounded, by their id: a share of each unit, as far as the
## hospital had room when the march came home. So don't add the two up:
## [code]losses[unit_id] - wounded.get(unit_id, 0)[/code] died. Empty when all of them did, or
## nobody fell.
var wounded: Dictionary[String, int] = {}
## The units the hostile army lost, the same way.
var enemy_losses: Dictionary[String, int] = {}


func seen_by(own_id: String) -> FourXReport:
	var seen := FourXMarchReport.new()
	seen.march_id = march_id
	seen.spawn_id = spawn_id
	seen.encounter_id = encounter_id
	seen.level = level
	seen.outcome = outcome
	seen.losses = losses.duplicate()
	seen.wounded = wounded.duplicate()
	seen.enemy_losses = enemy_losses.duplicate()
	return _copy_into(seen, own_id)
