@abstract
extends GutTest
## A client on some server, with a clock and a line in between that a test can move and disturb.

const HandClock := preload("hand_clock.gd")
const Line := preload("line.gd")
const SessionMemory := preload("res://addons/4x_client/session/session_memory.gd")

const PACK_FOLDER := "res://tests/content"

var clock: HandClock
var line: Line
var sessions: SessionMemory
var client: FourXClient
## What the client told, in order: "changed", "lost", "restored", and jobs like "hall 2", "3 guard".
var news: Array[String]
## Why the server ended a session, once for every time.
var ended: Array[String]


func before_each() -> void:
	clock = HandClock.new()
	line = Line.new(start_server(), clock)
	sessions = SessionMemory.new()
	news = []
	ended = []
	client = make_client()


## A server that nobody has played on yet. It lives by `clock`.
@abstract func start_server() -> FourXConnection


## A client like after a restart of the game: it has only what was stored.
func make_client() -> FourXClient:
	var made := FourXClient.new(line, FourXPackFolder.new(PACK_FOLDER), sessions, clock)
	add_child_autofree(made)
	made.base_changed.connect(_note.bind("changed"))
	made.connection_lost.connect(_note.bind("lost"))
	made.connection_restored.connect(_note.bind("restored"))
	made.session_ended.connect(func(reason: String) -> void: ended.append(reason))
	made.build_finished.connect(
		func(build: FourXBuild) -> void: _note("%s %d" % [build.building_id, build.level])
	)
	made.training_finished.connect(
		func(training: FourXTraining) -> void: _note("%d %s" % [training.count, training.unit_id])
	)
	made.research_finished.connect(
		func(job: FourXResearch) -> void: _note("%s %d" % [job.research_id, job.level])
	)
	return made


## Closes the game and opens it again.
func restart() -> void:
	client.free()
	client = make_client()


## The jobs that were told to be finished.
func finished() -> Array[String]:
	return news.filter(
		func(entry: String) -> bool: return entry not in ["changed", "lost", "restored"]
	)


func reasons(missing: Array[FourXMissing]) -> Array[String]:
	var found: Array[String] = []
	for entry: FourXMissing in missing:
		found.append(entry.reason)
	return found


func _note(entry: String) -> void:
	news.append(entry)
