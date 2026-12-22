extends GutTest

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const MapPiece := preload("res://addons/4x_client/map/map_piece.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const AS_OF_MS := 1_800_000_000_000
const EMPTY := {
	"asOf": "2027-01-15T08:00:00.000Z", "baseSize": 2, "bases": [], "spawns": [], "nodes": []
}


func test_is_old_some_seconds_after_the_moment_it_is_from() -> void:
	assert_eq(_piece({}, AS_OF_MS - 300).old_from_ms, AS_OF_MS + 10_000)


## Else a piece would be read again and again, or stay as it is for as long as the clock is wrong.
func test_does_not_trust_a_clock_that_is_off() -> void:
	assert_eq(_piece({}, AS_OF_MS + 60_000).old_from_ms, AS_OF_MS + 70_000)
	assert_eq(_piece({}, AS_OF_MS - 60_000).old_from_ms, AS_OF_MS - 40_000)


func test_reads_a_base_with_and_without_what_it_can_leave_out() -> void:
	var profile := {"name": "A", "avatar": "x", "frame": null, "motto": null, "allianceTag": null}
	var all := {"name": "B", "avatar": "y", "frame": "z", "motto": "Hi", "allianceTag": "ABC"}
	var piece := _piece(
		{
			"baseSize": 3,
			"bases":
			[
				{"id": "a", "x": 3, "y": 6, "profile": profile},
				{"id": "b", "x": 0, "y": 0, "profile": all}
			]
		}
	)

	var own := piece.bases[1]
	assert_eq(piece.bases[0].tiles, Rect2i(3, 6, 3, 3))
	assert_eq(
		[piece.bases[0].frame, piece.bases[0].motto, piece.bases[0].alliance_tag], ["", "", ""]
	)
	assert_eq([own.frame, own.motto, own.alliance_tag], ["z", "Hi", "ABC"])
	assert_false(piece.bases[0].is_own)
	assert_true(own.is_own)


## The server's pack can be newer than the one in the game.
func test_shows_what_the_pack_of_the_game_does_not_have() -> void:
	var spawn := {"id": "new", "encounterId": "dragons", "level": 9, "x": 1, "y": 2, "up": true}
	var node := {"id": "new", "resource": "amber", "x": 3, "y": 4, "left": 12.7}
	var piece := _piece({"spawns": [spawn], "nodes": [node]})

	assert_eq([piece.spawns[0].encounter_id, piece.spawns[0].level], ["dragons", 9])
	assert_eq(piece.spawns[0].army, {})
	assert_eq(piece.spawns[0].reward.resources, {})
	assert_eq([piece.nodes[0].resource_id, piece.nodes[0].left], ["amber", 12])
	assert_eq([piece.nodes[0].level, piece.nodes[0].amount], [0, 0])


func test_notes_what_it_can_not_read() -> void:
	var problems: Array[String] = []
	var answer := JsonRecord.of(EMPTY.merged({"spawns": [{}]}, true), "", problems)
	MapPiece.of(answer, AS_OF_MS, _pack(), "")

	assert_has(problems, "spawns[0].id should be a text")
	assert_has(problems, "spawns[0].up should be true or false")


## The player's base is "b".
func _piece(fields: Dictionary, at_ms: int = AS_OF_MS) -> MapPiece:
	var problems: Array[String] = []
	var answer := JsonRecord.of(fields.merged(EMPTY), "", problems)
	var piece := MapPiece.of(answer, at_ms, _pack(), "b")
	assert_eq(problems, [])
	return piece


func _pack() -> Pack:
	return Pack.new(FourXPackFolder.new("res://tests/content"))
