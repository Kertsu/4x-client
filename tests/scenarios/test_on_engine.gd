extends "scenarios.gd"
## Needs the real engine, so it only runs with scripts/test_engine.sh.

const EngineServer := preload("engine_server.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

## While recording, what the engine answers is written down instead of compared.
var _is_recording := OS.has_environment("FOUR_X_RECORD")
var _recorded := {}

var _engine: EngineServer

## Without a return type, like GUT's own. Godot doesn't see them as the same otherwise.
@warning_ignore("untyped_declaration")
func should_skip_script():
	if OS.has_environment("FOUR_X_ENGINE_URL"):
		return false

	return "needs the real engine, see scripts/test_engine.sh"


## No scenario sees the players of another one.
func before_each() -> void:
	super()
	await _engine.open_world()


func start_server() -> FourXConnection:
	_engine = EngineServer.new(clock)
	return _engine


func skip(seconds: float) -> void:
	_engine.skip(seconds)


func set_busy(is_busy: bool) -> void:
	_engine.is_busy = is_busy


func compare_answers(scenario: String, answers: Array[String]) -> void:
	if not _is_recording:
		super(scenario, answers)
	elif not answers.is_empty():
		_recorded[scenario] = answers


func after_all() -> void:
	if _is_recording:
		var file := FileAccess.open(ANSWERS_FILE, FileAccess.WRITE)
		file.store_line(JSON.stringify(_recorded, "    "))


func test_has_the_world_to_itself() -> void:
	await client.sign_in()
	await before_each()
	# The fake server has no map, so there is nothing to compare.
	line.switch_to(_engine)
	await client.sign_in()
	var bases: Array = (await _ask("/accounts/me/bases"))["bases"]
	var world: Dictionary = bases[0]["world"]

	var on_the_map: Array = (await _ask("/map?worldId=%s" % world["id"]))["bases"]
	assert_eq(on_the_map.size(), 1, "without the player from before")


func test_reads_the_example_pack_of_the_engine() -> void:
	var folder := OS.get_environment("FOUR_X_ENGINE").path_join("content/fixture")
	var pack := Pack.new(FourXPackFolder.new(folder))

	assert_eq(pack.problems, [])
	assert_gt(pack.buildings.size(), 0)
	assert_gt(pack.units.size(), 0)
	assert_gt(pack.items.size(), 0)


## What the engine answers to a question that the client doesn't ask.
func _ask(path: String) -> Dictionary:
	var question := RequestScript.read(path)
	question.token = line.sent[-1].token
	return (await _engine.send(question)).body
