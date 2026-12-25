extends "../support/client_test.gd"
## The pack as the fake server hands it out, and a newer one on it.

const ChangedPack := preload("../support/changed_pack.gd")
const FakePlayer := preload("res://addons/4x_client/fake/fake_player.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")
const Sha256 := preload("res://addons/4x_client/shared/sha256.gd")

const MANIFEST := "/content/manifest"


func test_only_a_player_gets_the_manifest() -> void:
	assert_eq((await _get_answer(MANIFEST, "")).status, 401)
	await client.sign_in()
	assert_eq((await _get_answer(MANIFEST)).status, 200)

	server.end_session()
	var refusal := await _get_answer(MANIFEST)
	assert_eq(refusal.code(), "SESSION_REVOKED")


func test_every_key_is_the_hash_of_what_it_sends() -> void:
	await client.sign_in()
	var manifest := (await _get_answer(MANIFEST)).body
	var files: Dictionary = manifest.files
	assert_eq(str(manifest.version), "1")
	assert_has(files, "buildings/20-producers.json")
	assert_does_not_have(files, "drops.json")

	for path: String in files:
		var key: String = files[path]
		var answer := await _get_answer("/content/files/%s" % key, "")
		assert_eq(answer.status, 200)
		assert_eq(Sha256.of(answer.bytes), key)


## A file doesn't, because a cache may have kept it.
func test_names_the_pack_with_every_answer() -> void:
	await client.sign_in()
	var manifest: Dictionary = (await _get_answer(MANIFEST)).body
	var name_of_pack: String = manifest.hash
	for path: String in [MANIFEST, "/bases/nobody", "/content/files/nothing"]:
		assert_eq((await _get_answer(path)).pack_hash, name_of_pack, path)
	server.is_busy = true
	assert_eq((await _get_answer(MANIFEST)).pack_hash, name_of_pack)
	server.is_busy = false
	var files: Dictionary = manifest.files
	var file := await _get_answer("/content/files/%s" % files["units.json"])
	assert_eq(file.pack_hash, "")


func test_leaves_out_what_is_for_servers_only() -> void:
	var info := {
		"id": "a",
		"version": "2",
		"minClientVersion": {"ios": "1.4"},
		"serverOnly": ["events.json"],
		"note": "not for players",
	}
	var changes := {
		"pack.json": info,
		"shops.json": [],
		"drops/eggs.json": [],
		"readme.json": {},
		"chat.json": {},
		"notifications.json": {}
	}
	server.update_pack(ChangedPack.new(PACK_FOLDER, changes))
	await client.sign_in()
	var files: Dictionary = (await _get_answer(MANIFEST)).body.files

	for path: String in [
		"events.json", "shops.json", "drops/eggs.json", "drops.json", "readme.json"
	]:
		assert_does_not_have(files, path)
	for path: String in ["chat.json", "notifications.json"]:
		assert_has(files, path, "also what the client doesn't read")
	var shown := await _get_answer("/content/files/%s" % files["pack.json"])
	assert_eq(shown.body, {"id": "a", "version": "2", "minClientVersion": {"ios": "1.4"}})


func test_knows_only_the_files_of_the_pack_that_runs() -> void:
	await client.sign_in()
	var before: Dictionary = (await _get_answer(MANIFEST)).body
	var files_before: Dictionary = before.files
	server.update_pack(ChangedPack.new(PACK_FOLDER, {"units.json": []}))
	var after: Dictionary = (await _get_answer(MANIFEST)).body
	var files_after: Dictionary = after.files

	assert_ne(str(after.hash), str(before.hash))
	var gone := await _get_answer("/content/files/%s" % files_before["units.json"])
	assert_eq([gone.status, gone.code()], [404, "UNKNOWN_PACK_FILE"])
	assert_eq(str(files_after["items.json"]), str(files_before["items.json"]))


## The server plays by the new pack at once, and the base has what it had.
func test_a_base_goes_on_with_a_newer_pack() -> void:
	server.set_amount("food", 80)
	server.set_vip_level(1)
	await client.sign_in()
	assert_true((await client.upgrade("barracks")).ok)
	var neighbour := add_player(server)
	await neighbour.client.sign_in()
	server.update_pack(_newer_pack())
	assert_eq(client.builds().size(), 1)

	assert_eq(client.amount_of("ore"), 0)
	assert_eq(client.level_of("mine"), 0)
	assert_eq(client.vip.level(), 1)
	clock.advance(60)
	assert_eq(client.level_of("barracks"), 1)
	assert_true(
		(await client.upgrade("mine")).ok, "the client doesn't know it, but the server does"
	)
	assert_eq((await client.train("guard", 1)).reason, "INSUFFICIENT_RESOURCES")

	# Everybody has the new slot, whoever signed in last.
	for player: FakePlayer in server._players.values():
		assert_eq(player.base.levels["mine"].size(), 1)


func test_a_newer_pack_has_its_own_offers_names_and_places() -> void:
	await client.sign_in()
	var id := server.add_event("busy-hands")
	server.set_node("meadow", 5)
	server.update_pack(_newer_pack())

	client.store.offers()
	client.events.all()
	client.map.nodes_in(Rect2i(0, 0, 5, 5))
	clock.advance(1)
	assert_eq(client.store.offers().size(), 1)
	assert_eq(client.events.all()[0].id, id)
	assert_eq(client.events.all()[0].tiers.size(), 1)
	var nodes := client.map.nodes_in(Rect2i(0, 0, 5, 5))
	assert_eq(nodes.filter(func(node: FourXMapNode) -> bool: return node.left == 5).size(), 1)
	server.set_node("new-meadow", 3)
	assert_ne(server.add_player("Bob", Vector2i(6, 8)), "", "the map is bigger")
	assert_eq(server.add_player("Ada", Vector2i(8, 8)), "", "the new place is taken")
	assert_push_error("no place for Ada")
	server.set_items("name-tag", 1)
	server.set_items("lucky-box", 1)
	server.decide_next_roll("lucky-box", "new-prize")
	assert_eq((await client.use_item("lucky-box")).entries, {"new-prize": 1})
	server.set_vip_level(2)
	assert_eq((await client.profile.rename("Newly Banned")).reason, "NAME_NOT_ALLOWED")


## A prepared player who hasn't signed in yet is one, too.
func test_a_player_who_comes_after_the_update_has_what_is_new() -> void:
	server.update_pack(_newer_pack())
	await client.sign_in()
	assert_eq(client.level_of("mine"), 0)
	assert_eq(client.level_of("hall"), 1)
	assert_eq(client.amount_of("ore"), 7)


func _newer_pack() -> ChangedPack:
	var before := ChangedPack.new(PACK_FOLDER)
	var resources: Array = before.content_of("resources.json")
	resources.append({"id": "ore", "starting": 7, "defaultStorage": 100})
	var units: Array = before.content_of("units.json")
	units[0].trainCost = {"ore": 1}
	var profile: Dictionary = before.content_of("profile.json")
	profile.bannedNamePatterns = ["newly"]
	var map: Dictionary = before.content_of("map.json")
	var nodes: Array = map.nodes
	var meadow: Dictionary = nodes[0]
	nodes.append(meadow.merged({"id": "new-meadow", "x": 8, "y": 8}, true))
	map.width = 10
	map.height = 10
	var drops := {
		"id": "box",
		"entries": [{"id": "new-prize", "weight": 1, "reward": {"resources": {"food": 1}}}],
	}
	var events: Array = before.content_of("events.json")
	var tiers: Array = events[0].tiers
	events[0].tiers = tiers.slice(0, 1)
	var offers: Array = before.content_of("store.json")
	return (
		ChangedPack
		. new(
			PACK_FOLDER,
			{
				"pack.json": {"id": "4x-client-tests", "version": "2"},
				"resources.json": resources,
				"buildings/40-new.json": {"id": "mine", "levels": [{"buildSeconds": 5}]},
				"units.json": units,
				"profile.json": profile,
				"map.json": map,
				"drops.json": [drops],
				"events.json": events,
				"store.json": offers.slice(0, 1),
			}
		)
	)


func _get_answer(path: String, token: String = _token()) -> FourXConnection.Answer:
	var request := RequestScript.read(path)
	request.token = token
	return await server.send(request)


func _token() -> String:
	return client._courier.access.token
