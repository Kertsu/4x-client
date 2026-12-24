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


## Another phone of the player sends this march, so the client only hears of it from the base.
func test_shows_what_gatherers_do_on_the_map() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	await pass_time(15)
	assert_true((await client.train("guard", 8)).ok)
	await pass_time(50)

	await _send_troops({"nodeId": "meadow", "army": {"guard": 8}})
	await pass_time(10)
	await _look_at_the_map()
	var meadow := client.map.nodes_in(Rect2i(1, 1, 1, 1))[0]
	assert_eq(meadow.left, 40)
	assert_eq(meadow.occupied_by, client.map.bases_in(client.map.home())[0].id)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()
	assert_eq(client.units_of("guard"), 0)
	var march := client.marches.all()[0]
	assert_eq([march.node_id, march.phase], ["meadow", FourXMarch.GATHERING])
	assert_eq(client.marches.gathered_by(march), 8)

	await pass_time(40)
	await _look_at_the_map()
	meadow = client.map.nodes_in(Rect2i(1, 1, 1, 1))[0]
	assert_eq([meadow.left, meadow.occupied_by], [0, ""])
	assert_between(meadow.seconds_until_full, 45.0, 60.0)

	await pass_time(60)
	assert_eq(client.map.nodes_in(Rect2i(1, 1, 1, 1))[0].left, 40)
	await _look_at_the_map()
	assert_eq(client.map.nodes_in(Rect2i(1, 1, 1, 1))[0].left, 40, "and the engine agrees")


func test_reads_the_example_pack_of_the_engine() -> void:
	var folder := OS.get_environment("FOUR_X_ENGINE").path_join("content/fixture")
	var pack := Pack.new(FourXPackFolder.new(folder))

	assert_eq(pack.problems, [])
	assert_gt(pack.buildings.size(), 0)
	assert_gt(pack.units.size(), 0)
	assert_gt(pack.items.size(), 0)
	assert_gt(pack.map.spawns.size(), 0)
	assert_gt(pack.map.nodes.size(), 0)
	assert_gt(pack.encounters.size(), 0)


func _send_troops(march: Dictionary) -> void:
	var path := "/bases/%s/marches" % sessions.find_session("line").base_id
	var order := RequestScript.action(path, march)
	order.token = line.sent[-1].token
	assert_true((await _engine.send(order)).is_ok())


func _look_at_the_map() -> void:
	client.map.is_known(Rect2i(Vector2i.ZERO, client.map.size()))
	await pass_time(0.5)
