extends "scenario_test.gd"
## What only the real engine can show, so only scripts/test_engine.sh runs it.

const Pack := preload("res://addons/4x_client/pack/pack.gd")
const Uuid := preload("res://addons/4x_client/shared/uuid.gd")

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


## The fake server has one world. Both players share the event here, and none of its places.
func test_every_world_has_a_ranking_of_its_own() -> void:
	await client.sign_in()
	await _engine.open_world(pack_folder())
	var other := join()
	await other.client.sign_in()
	await add_event("busy-hands", 0)
	var players: Array[FourXClient] = [client, other.client]
	for player: FourXClient in players:
		assert_true((await player.upgrade("storehouse")).ok)
	await pass_time(10)
	for player: FourXClient in players:
		# The server counts what it has saved, and saves the base with every order.
		assert_true((await player.profile.set_avatar("first")).ok)
		player.events.all()
		await pass_time(0)
		var event := player.events.all()[0]
		player.events.ranking(event)
		await pass_time(0)

		var places := player.events.ranking(event)
		assert_eq(places.size(), 1)
		assert_eq([places[0].rank, places[0].is_own], [1, true])
		assert_eq(player.events.own_place(event).rank, 1)


## This client can't set what an alliance wants, so the leader does it with something else.
func test_too_little_power_is_a_reason() -> void:
	await client.sign_in()
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	var hall := client.alliance.mine().id
	var other := join()
	await other.client.sign_in()
	assert_true((await other.client.alliance.ask_to_join(hall)).ok)
	await _order("alliance/join-settings", {"requirements": {"minPower": 1}}, RequestScript.PATCH)

	assert_eq((await other.client.alliance.ask_to_join(hall)).reason, "REQUIREMENTS_NOT_MET")
	other.client.alliance.asked()
	await pass_time(10)
	other.client.alliance.asked()
	await pass_time(0)
	assert_eq(other.client.alliance.asked(), hall, "what was asked before stays")
	var base_id := other.sessions.find_session("line").base_id
	assert_true((await client.alliance.approve(base_id)).ok)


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
	await _order("marches", march)


## Gives an order that this client doesn't know.
func _order(what: String, body: Dictionary, method: String = RequestScript.POST) -> void:
	var path := "/bases/%s/%s" % [sessions.find_session("line").base_id, what]
	var order := RequestScript.action(path, body, Uuid.random(), method)
	order.token = line.sent[-1].token
	assert_true((await _engine.send(order)).is_ok())


func _look_at_the_map() -> void:
	client.map.is_known(Rect2i(Vector2i.ZERO, client.map.size()))
	await pass_time(0.5)
