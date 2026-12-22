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


func start_server() -> FourXConnection:
	_engine = EngineServer.new(clock)
	return _engine


func skip(seconds: float) -> void:
	_engine.skip(seconds)


func set_busy(is_busy: bool) -> void:
	_engine.is_busy = is_busy


func claim_daily_reward() -> void:
	var base_id := sessions.find_session("line").base_id
	var claim := RequestScript.action("/bases/%s/sign-in" % base_id)
	claim.token = line.sent[-1].token
	var answer := await _engine.send(claim)
	assert_true(answer.is_ok(), "the engine gives the daily reward")


func compare_answers(scenario: String, answers: Array[String]) -> void:
	if not _is_recording:
		super(scenario, answers)
	elif not answers.is_empty():
		_recorded[scenario] = answers


func after_all() -> void:
	if _is_recording:
		var file := FileAccess.open(ANSWERS_FILE, FileAccess.WRITE)
		file.store_line(JSON.stringify(_recorded, "    "))


func test_reads_the_example_pack_of_the_engine() -> void:
	var folder := OS.get_environment("FOUR_X_ENGINE").path_join("content/fixture")
	var pack := Pack.new(FourXPackFolder.new(folder))

	assert_eq(pack.problems, [])
	assert_gt(pack.buildings.size(), 0)
	assert_gt(pack.units.size(), 0)
	assert_gt(pack.items.size(), 0)
