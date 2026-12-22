extends "scenario_test.gd"
## What only the real engine can show, so only scripts/test_engine.sh runs it.

const Pack := preload("res://addons/4x_client/pack/pack.gd")

## Without a return type, like GUT's own. Godot doesn't see them as the same otherwise.
@warning_ignore("untyped_declaration")
func should_skip_script():
	if EngineServer.is_running():
		return false

	return "needs the real engine, see scripts/test_engine.sh"


## The fake server has none of this, so there is nothing to compare.
func after_each() -> void:
	await until_answered()


func test_every_scenario_has_a_world_to_itself() -> void:
	await client.sign_in()
	await before_each()
	await client.sign_in()
	var bases: Array = (await _ask("/accounts/me/bases"))["bases"]
	var world: Dictionary = bases[0]["world"]

	# This much shows both places for a base.
	var path := "/map?worldId=%s&x=0&y=0&width=3&height=3" % world["id"]
	var on_the_map: Array = (await _ask(path))["bases"]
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
