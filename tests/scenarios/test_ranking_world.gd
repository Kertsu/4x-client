extends "scenario_test.gd"
## A ranking is the one of a world. The client always asks for the player's own, so what the server
## says to anything else is asked for here without it. The fake server has one world, so what two of
## them show is in `test_real_engine.gd`.

const Uuid := preload("res://addons/4x_client/shared/uuid.gd")


func pack_folder() -> String:
	return "res://tests/content_with_rankings"


func test_a_ranking_needs_a_world() -> void:
	await client.sign_in()
	await add_event("race", 0)
	client.events.all()
	await pass_time(0)
	var known := client.events.all()[0].id
	var world_id := client._keeper.state.home_world_id
	for query: String in [
		"",
		"?scope=personal",
		"?worldId=",
		"?worldId=nobody",
		"?worldId=" + Uuid.random(),
		"?worldId=" + world_id,
		"?worldId=" + world_id.to_upper(),
	]:
		await _ask(known, query)
	await _ask(known.to_upper(), "?worldId=" + world_id)
	# What is wrong with the event is said before what is wrong with the world.
	await _ask(Uuid.random(), "?worldId=" + Uuid.random())
	await _ask(Uuid.random(), "")
	var here := "?worldId=%s&baseId=" % world_id
	await _ask(known, here)
	await _ask(known, here + "nobody")
	await _ask(known, here + Uuid.random())
	await _ask(Uuid.random(), here + "nobody")
	# And what is wrong with the world before what is wrong with the base.
	await _ask(known, "?worldId=%s&baseId=%s" % [Uuid.random(), Uuid.random()])


func _ask(event_id: String, query: String) -> void:
	var request := RequestScript.read("/events/%s/leaderboard%s" % [event_id, query])
	request.token = line.sent[-1].token
	await line.send(request)
