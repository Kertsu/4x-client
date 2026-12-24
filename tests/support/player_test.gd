@abstract
extends GutTest
## A client on some server, with a clock and a line in between that a test can move and disturb.

const HandClock := preload("hand_clock.gd")
const Line := preload("line.gd")
const OtherPlayer := preload("other_player.gd")
const SessionMemory := preload("res://addons/4x_client/session/session_memory.gd")

const PACK_FOLDER := "res://tests/content"

var clock: HandClock
var line: Line
var sessions: SessionMemory
var client: FourXClient
## What the client told, in order: "changed", "lost", "restored", and jobs like "hall 2",
## "3 guard", "healed 3 guard", or "farm #1 2" for a building that isn't in the first slot. For a
## perk, "builder is over". For a march to the den, "den won" when it has arrived and "den home".
## For one to the meadow "meadow gathering" when it begins, "meadow gathered 40", and "meadow home".
## For a VIP level, "vip 2".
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


## The content pack that everybody plays with.
func pack_folder() -> String:
	return PACK_FOLDER


## What the game gives its client. It reads `pack_folder()`.
func pack_of_the_game() -> FourXPackFolder:
	return FourXPackFolder.new(pack_folder())


## A client like after a restart of the game: it has only what was stored.
func make_client() -> FourXClient:
	return _make_client(line, sessions, news, ended)


## Another player, on `connection` to the same server.
func add_player(connection: FourXConnection) -> OtherPlayer:
	var other := OtherPlayer.new(Line.new(connection, clock))
	other.client = _make_client(other.line, other.sessions, other.news, other.ended)
	return other


## Closes the game and opens it again.
func restart() -> void:
	client.free()
	client = make_client()


func restart_other(other: OtherPlayer) -> void:
	other.client.free()
	other.client = _make_client(other.line, other.sessions, other.news, other.ended)


## The jobs that were told to be finished, the perks that were told to be over, what marches did and
## the VIP levels that were reached.
func finished(told: Array[String] = news) -> Array[String]:
	return told.filter(
		func(entry: String) -> bool: return entry not in ["changed", "lost", "restored"]
	)


func reasons(missing: Array[FourXMissing]) -> Array[String]:
	var found: Array[String] = []
	for entry: FourXMissing in missing:
		found.append(entry.reason)
	return found


## What the client tells goes into `told`, and why its session ended into `reasons_told`.
func _make_client(
	own_line: Line, stored: SessionMemory, told: Array[String], reasons_told: Array[String]
) -> FourXClient:
	var made := FourXClient.new(own_line, pack_of_the_game(), stored, clock)
	add_child_autofree(made)
	made.base_changed.connect(_note.bind("changed", told))
	made.connection_lost.connect(_note.bind("lost", told))
	made.connection_restored.connect(_note.bind("restored", told))
	made.session_ended.connect(func(reason: String) -> void: reasons_told.append(reason))
	made.build_finished.connect(
		func(build: FourXBuild) -> void:
			var place := " #%d" % build.slot if build.slot > 0 else ""
			_note("%s%s %d" % [build.building_id, place, build.level], told)
	)
	made.training_finished.connect(
		func(training: FourXTraining) -> void:
			_note("%d %s" % [training.count, training.unit_id], told)
	)
	made.healing_finished.connect(
		func(healing: FourXHealing) -> void:
			_note("healed %d %s" % [healing.count, healing.unit_id], told)
	)
	made.research_finished.connect(
		func(job: FourXResearch) -> void: _note("%s %d" % [job.research_id, job.level], told)
	)
	made.perk_ended.connect(func(perk: FourXPerk) -> void: _note("%s is over" % perk.item_id, told))
	made.marches.arrived.connect(
		func(march: FourXMarch) -> void:
			var has_begun := march.outcome in ["", FourXMarch.GATHERED] and march.node_id
			var how := FourXMarch.GATHERING if has_begun else march.outcome
			_note("%s %s" % [_target_of(march), how], told)
	)
	made.marches.gathered.connect(
		func(march: FourXMarch) -> void:
			var amount: int = march.reward.resources.get(march.resource_id, 0)
			_note("%s gathered %d" % [march.node_id, amount], told)
	)
	made.marches.returned.connect(
		func(march: FourXMarch) -> void: _note("%s home" % _target_of(march), told)
	)
	made.vip.level_reached.connect(func(level: int) -> void: _note("vip %d" % level, told))
	return made


func _target_of(march: FourXMarch) -> String:
	return march.node_id if march.node_id else march.spawn_id


func _note(entry: String, told: Array[String] = news) -> void:
	told.append(entry)
