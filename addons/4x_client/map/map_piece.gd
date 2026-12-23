extends "../part/part_state.gd"
## A piece of the map as one answer of the server describes it.

const JsonRecord := preload("../shared/json_record.gd")
const MapPiece := preload("map_piece.gd")
const Pack := preload("../pack/pack.gd")

## Other players change the map, so an answer is only good for a while.
const LIFE_MS := 10_000

var bases: Array[FourXMapBase] = []
var spawns: Array[FourXMapSpawn] = []
var nodes: Array[FourXMapNode] = []


## `at_ms` is when the server was asked, at the earliest. `own_id` is the player's base.
static func of(answer: JsonRecord, at_ms: int, pack: Pack, own_id: String) -> MapPiece:
	var piece := MapPiece.new()
	# The answer says when it is from. Another one of several servers may give it, and its clock can
	# be off. Without a limit the piece would then be old at once and be read without end, or stay.
	var as_of_ms := clampi(answer.moment_ms("asOf"), at_ms, at_ms + LIFE_MS)
	piece.old_from_ms = as_of_ms + LIFE_MS

	var base_size := answer.whole_number("baseSize")
	for entry: JsonRecord in answer.records("bases"):
		piece.bases.append(FourXMapBase.of(entry, base_size, own_id))
	for entry: JsonRecord in answer.records("spawns"):
		piece.spawns.append(FourXMapSpawn.of(entry, pack))
	for entry: JsonRecord in answer.records("nodes"):
		piece.nodes.append(FourXMapNode.of(entry, pack))
	return piece
