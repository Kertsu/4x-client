extends "support/client_test.gd"
## A game that plays by the server's pack. GUT also fails a test in which an error is logged.

const ChangedPack := preload("support/changed_pack.gd")
const Folders := preload("support/folders.gd")
const Meddler := preload("support/meddler.gd")
const PackKeeper := preload("res://addons/4x_client/content/pack_keeper.gd")
const PackInMemory := preload("support/pack_in_memory.gd")

const KEPT := "user://test_server_pack"
const FILES := KEPT + "/line/files"
const UNITS := "units.json"
const MANIFEST := "/content/manifest"
## Every file that a client gets of the tests' pack.
const FILE_COUNT := 19

## What the game came with. The server has the pack in `tests/content`, in which a guard costs 10.
var app_folder: String
var meddler: Meddler
var results: Array[FourXResult]


func before_each() -> void:
	app_folder = "user://test_app_pack"
	results = []
	# A run that was stopped leaves its files behind.
	Folders.remove(KEPT)
	_write_app_pack({UNITS: _units(40)})
	super()


func after_each() -> void:
	Folders.remove(KEPT)
	Folders.remove("user://test_app_pack")


func start_server() -> FourXConnection:
	super()
	meddler = Meddler.new(server)
	return meddler


func pack_of_the_game() -> FourXPackFolder:
	return FourXServerPack.new(app_folder, KEPT)


func test_plays_by_the_pack_of_the_server_after_signing_in() -> void:
	assert_eq(_cost(), 40.0)

	assert_true((await client.sign_in()).ok)
	assert_eq(_cost(), 10.0)
	assert_eq(news, ["changed"])
	# After the base, so that a player who isn't let in hears of it at once.
	assert_string_starts_with(line.sent[1].path, "/bases")
	assert_eq(line.sent[2].path, MANIFEST)
	assert_eq(_files_read(), FILE_COUNT)

	# The server takes what the client says is enough.
	server.set_level("barracks", 1)
	server.set_amount("food", 10)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(client.missing_for_training("guard", 1), [])
	assert_true((await client.train("guard", 1)).ok)


func test_the_next_start_needs_no_download() -> void:
	await client.sign_in()
	line.sent.clear()

	restart()
	assert_eq(_cost(), 10.0, "before signing in")
	assert_true((await client.sign_in()).ok)
	assert_eq(_cost(), 10.0)
	assert_eq(line.sent_to(MANIFEST).size(), 1)
	assert_eq(_files_read(), 0)


func test_has_the_last_pack_without_a_connection() -> void:
	await client.sign_in()
	restart()
	line.is_cut = true
	_sign_in()
	clock.advance(60)

	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_eq(_cost(), 10.0)


func test_reads_only_the_files_that_are_new() -> void:
	await client.sign_in()
	server.update_pack(ChangedPack.new(PACK_FOLDER, {UNITS: _units(70)}))
	line.sent.clear()
	restart()
	assert_eq(_cost(), 10.0)

	await client.sign_in()
	assert_eq(_cost(), 70.0)
	assert_eq(_files_read(), 1)
	assert_eq(DirAccess.get_files_at(FILES).size(), FILE_COUNT, "the old file is gone")


func test_gets_a_newer_pack_without_a_restart() -> void:
	await client.sign_in()
	server.update_pack(ChangedPack.new(PACK_FOLDER, {UNITS: _units(70)}))
	await client.upgrade("farm")
	assert_eq(_cost(), 10.0, "not while the game runs")

	client.sign_out()
	await client.sign_in()
	assert_eq(_cost(), 70.0)


func test_a_player_starts_over_with_the_pack_that_is_there() -> void:
	await client.sign_in()
	line.sent.clear()
	client.sign_out()
	assert_eq(_cost(), 10.0)

	await client.sign_in()
	assert_eq(_files_read(), 0)


func test_every_break_off_leaves_a_whole_pack() -> void:
	server.answer_delay_seconds = 0
	for files: int in FILE_COUNT:
		_write_app_pack({UNITS: _units(40), "roles.json": []})
		restart()
		line.sent.clear()
		line.is_cut = false
		var left := [files + 1]
		meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
			if _is_for_a_file(request):
				left[0] -= 1
				line.is_cut = left[0] == 0
			return answer
		_sign_in()
		clock.advance(60)
		meddler.meddle = Callable()

		# The last file that got through was the end of it when all others were there.
		assert_true(results[-1].ok)
		var is_new: bool = _cost() == 10.0
		assert_eq(client.role_ids().is_empty(), not is_new, "no mix after %d files" % files)
		restart()
		assert_eq(_cost() == 10.0, is_new, "the same after a restart")
		if is_new:
			return
	fail_test("it gets there in the end")


func test_goes_on_where_a_download_broke_off() -> void:
	_cut_after(5)
	_sign_in()
	clock.advance(60)
	assert_true(results[0].ok, "a player with a pack isn't kept out")
	assert_push_warning("4x-client can't use the server's pack: NO_ANSWER")
	assert_eq(_cost(), 40.0)

	line.is_cut = false
	line.sent.clear()
	restart()
	await client.sign_in()
	assert_eq(_cost(), 10.0)
	assert_eq(_files_read(), FILE_COUNT - 5)


## A try for a newer pack, and then the server went back.
func test_what_a_try_left_behind_goes() -> void:
	await client.sign_in()
	var units := ChangedPack.new(PACK_FOLDER, {UNITS: _units(70), "vip.json": {}})
	server.update_pack(units)
	_cut_after(1)
	restart()
	_sign_in()
	clock.advance(60)
	assert_eq(DirAccess.get_files_at(FILES).size(), FILE_COUNT + 1)

	server.update_pack(ChangedPack.new(PACK_FOLDER))
	meddler.meddle = Callable()
	line.is_cut = false
	restart()
	await client.sign_in()
	assert_eq(DirAccess.get_files_at(FILES).size(), FILE_COUNT)
	assert_eq(_cost(), 10.0)


func test_does_not_keep_a_player_out_who_has_a_pack() -> void:
	server.answer_delay_seconds = 1
	_sign_in()
	clock.advance(PackKeeper.PATIENCE_SECONDS + 3)
	assert_eq(results.size(), 1)
	assert_true(client.is_signed_in())
	assert_eq(_cost(), 40.0)

	# The next time it has the rest.
	restart()
	server.answer_delay_seconds = 0
	await client.sign_in()
	assert_eq(_cost(), 10.0)


func test_a_busy_server_keeps_nobody_out_for_long() -> void:
	line.busy_path = MANIFEST
	_sign_in()
	clock.advance(PackKeeper.PATIENCE_SECONDS + 3)
	assert_true(results[0].ok)
	assert_eq(_cost(), 40.0)


func test_a_wrong_file_is_read_again() -> void:
	var wrong := [2]
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if _is_for_a_file(request) and wrong[0] > 0:
			wrong[0] -= 1
			answer.bytes = "[]".to_utf8_buffer()
		return answer
	_sign_in()
	assert_eq(results, [])
	clock.advance(1)
	assert_eq(results, [])
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq(_cost(), 10.0)
	assert_eq(_files_read(), FILE_COUNT + 2)


func test_gives_up_on_a_file_that_stays_wrong() -> void:
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if _is_for_a_file(request):
			answer.bytes = "[]".to_utf8_buffer()
		return answer
	_sign_in()
	clock.advance(PackKeeper.MOST_TRIES)

	assert_true(results[0].ok)
	assert_eq(_cost(), 40.0)
	assert_eq(_files_read(), PackKeeper.MOST_TRIES)
	assert_false(DirAccess.dir_exists_absolute(FILES), "nothing wrong was kept")
	assert_push_warning("WRONG_PACK_FILE")


## The manifest came from the old server, and the new one doesn't have its file any more.
func test_begins_again_while_the_server_is_being_replaced() -> void:
	var newer := ChangedPack.new(PACK_FOLDER, {UNITS: _units(70)})
	var is_replaced := [false]
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if request.path == MANIFEST and not is_replaced[0]:
			is_replaced[0] = true
			server.update_pack(newer)
		return answer
	_sign_in()
	assert_eq(results, [])
	assert_eq(_cost(), 40.0)
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq(_cost(), 70.0)
	assert_eq(line.sent_to(MANIFEST).size(), 2)


func test_gives_up_while_two_servers_disagree() -> void:
	var packs: Array[ChangedPack] = [
		ChangedPack.new(PACK_FOLDER, {UNITS: _units(70)}),
		ChangedPack.new(PACK_FOLDER, {UNITS: _units(80)}),
	]
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if request.path == MANIFEST:
			packs.reverse()
			server.update_pack(packs[0])
		return answer
	_sign_in()
	clock.advance(PackKeeper.MOST_TRIES)

	assert_true(results[0].ok)
	assert_eq(_cost(), 40.0)
	assert_eq(line.sent_to(MANIFEST).size(), PackKeeper.MOST_TRIES)
	assert_push_warning("UNKNOWN_PACK_FILE")


func test_a_damaged_file_is_found_and_read_again() -> void:
	await client.sign_in()
	var damaged := DirAccess.get_files_at(FILES)[3]
	_write(FILES.path_join(damaged), "[]")
	line.sent.clear()

	restart()
	assert_eq(_cost(), 40.0, "the whole pack of the game, not a part of the server's")
	await client.sign_in()
	assert_eq(_cost(), 10.0)
	assert_eq(line.sent_to(damaged.get_basename()).size(), 1)
	assert_eq(_files_read(), 1)


func test_a_damaged_manifest_costs_no_file() -> void:
	await client.sign_in()
	_write(KEPT + "/line/manifest.json", '{"files": {"pack.json": "..')
	line.sent.clear()

	restart()
	assert_push_warning("can't read the stored pack")
	assert_eq(_cost(), 40.0)
	await client.sign_in()
	assert_eq(_cost(), 10.0)
	assert_eq(_files_read(), 0)


func test_no_name_of_the_server_becomes_a_file() -> void:
	for key: String in ["../../evil", "A".repeat(64), "a".repeat(63), "a".repeat(64) + "\n"]:
		meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
			if request.path == MANIFEST:
				answer.body = {"files": {"../../evil.json": key}}
			return answer
		restart()
		_sign_in()
		clock.advance(PackKeeper.MOST_TRIES)
		assert_true(results[-1].ok)
		assert_push_warning("the key of ../../evil.json is no hash")
		assert_eq(_files_read(), 0)
		assert_eq(_cost(), 40.0)


func test_a_pack_it_can_not_use_changes_nothing() -> void:
	server.update_pack(_pack_with_hidden("resources.json"))
	assert_true((await client.sign_in()).ok)
	assert_push_warning("resources should be a list")
	assert_eq(_cost(), 40.0)

	restart()
	assert_eq(_cost(), 40.0)


## The base is from before the pack was read.
func test_tells_what_ends_while_the_pack_is_read() -> void:
	server.add_build("barracks", 5)
	server.add_perk("builder", 5)
	await client.sign_in()
	restart()
	news.clear()
	server.answer_delay_seconds = 2
	_sign_in()
	clock.advance(8)

	assert_true(results[0].ok)
	assert_eq(news[0], "changed")
	assert_eq(finished(), ["barracks 1", "builder is over"])
	clock.advance(30)
	assert_eq(finished().size(), 2, "only once")


## A phone that is full in the middle still has the last whole pack, however often it tries.
func test_a_pack_that_was_not_stored_takes_nothing_away() -> void:
	await client.sign_in()
	var newer := ChangedPack.new(PACK_FOLDER, {UNITS: _units(70)})
	server.update_pack(newer)
	var blocked := FILES.path_join(newer.Sha256.of(newer.read_files()[UNITS]) + ".json")
	DirAccess.make_dir_absolute(blocked)
	for time: int in 2:
		server.end_session()
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		assert_false(client.is_signed_in())
		await client.sign_in()
		assert_push_error("4x-client can't store the server's pack")
		assert_eq(_cost(), 70.0)

	restart()
	assert_eq(_cost(), 10.0)
	DirAccess.remove_absolute(blocked)
	await client.sign_in()
	restart()
	assert_eq(_cost(), 70.0)


func test_says_when_the_manifest_can_not_be_stored() -> void:
	DirAccess.make_dir_recursive_absolute(KEPT + "/line/manifest.json.new")
	assert_true((await client.sign_in()).ok)
	assert_push_error("4x-client can't store the server's pack")
	assert_eq(_cost(), 10.0)


## Such as after an update of the add-on that needs more of a pack.
func test_a_kept_pack_that_can_not_be_read_any_more_is_not_used() -> void:
	await client.sign_in()
	var manifest: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(KEPT + "/line/manifest.json")
	)
	var files: Dictionary = manifest.files
	files.erase("resources.json")
	_write(KEPT + "/line/manifest.json", JSON.stringify(manifest))

	restart()
	assert_eq(_cost(), 40.0)
	await client.sign_in()
	assert_eq(_cost(), 10.0)


## A phone without room. The pack holds until the game is closed.
func test_plays_by_a_pack_that_it_can_not_store() -> void:
	_write(KEPT, "")
	assert_true((await client.sign_in()).ok)
	assert_push_error("4x-client can't store the server's pack")
	assert_engine_error("Could not create directory")
	assert_eq(_cost(), 10.0)

	restart()
	assert_eq(_cost(), 40.0)
	DirAccess.remove_absolute(KEPT)


func test_a_game_whose_own_pack_is_broken_waits_for_the_one_of_the_server() -> void:
	_write_app_pack({"resources.json": "nothing"})
	restart()
	assert_push_error("4x-client can't read the game's own pack: resources should be a list")
	server.answer_delay_seconds = 1
	_sign_in()
	clock.advance(PackKeeper.PATIENCE_SECONDS + 3)
	assert_eq(results, [], "longer than with a pack")
	clock.advance(20)

	assert_true(results[0].ok)
	assert_eq(_cost(), 10.0)

	restart()
	assert_push_error("can't read the game's own pack", "also while the server's is used")
	assert_eq(_cost(), 10.0)


func test_says_why_when_there_is_no_pack_at_all() -> void:
	_write_app_pack({"units.json": "nothing"})
	restart()
	assert_push_error("can't read the game's own pack")
	line.silent_path = MANIFEST
	_sign_in()
	clock.advance(60)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_false(client.is_signed_in())

	line.silent_path = ""
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if request.path == MANIFEST:
			return FourXConnection.Answer.of(429, '{"error": "RATE_LIMITED"}')
		return answer
	assert_eq((await client.sign_in()).reason, "RATE_LIMITED")

	meddler.meddle = Callable()
	server.update_pack(_pack_with_hidden("resources.json"))
	var result := await client.sign_in()
	assert_eq(result.reason, FourXResult.PACK_UNREADABLE)
	assert_string_contains(result.message, "units should be a list")
	assert_string_contains(result.message, "resources should be a list")
	assert_false(client.is_signed_in())

	server.update_pack(ChangedPack.new(PACK_FOLDER))
	assert_true((await client.sign_in()).ok)


func test_a_player_who_is_sent_away_meanwhile_is_not_in() -> void:
	server.answer_delay_seconds = 1
	_sign_in()
	clock.advance(4.5)
	client.sign_out()
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_false(client.is_signed_in())
	clock.advance(60)
	assert_eq(_cost(), 40.0)

	# The first new try waits until the server says that somebody else plays.
	_sign_in()
	clock.advance(2.5)
	server.end_session()
	clock.advance(1)
	assert_eq(results[1].reason, "SESSION_REVOKED")
	assert_false(client.is_signed_in())
	assert_eq(ended, [])


func test_a_player_who_leaves_between_two_tries_is_not_in() -> void:
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if _is_for_a_file(request):
			answer.bytes = PackedByteArray()
		return answer
	_sign_in()
	assert_eq(results, [])
	client.sign_out()
	assert_eq(results[0].reason, FourXResult.NO_ANSWER, "at once")

	# Another player starts right away, and nothing is left of the first try.
	meddler.meddle = Callable()
	line.sent.clear()
	assert_true((await client.sign_in()).ok)
	assert_eq(_cost(), 10.0)
	clock.advance(60)
	assert_eq(line.sent_to(MANIFEST).size(), 1)


func test_a_freed_client_reads_no_more_files() -> void:
	server.answer_delay_seconds = 1
	_sign_in()
	clock.advance(4.5)
	client.free()
	line.sent.clear()
	clock.advance(60)

	assert_eq(line.sent, [])
	assert_eq(results, [])
	client = make_client()


func test_each_server_has_a_pack_of_its_own() -> void:
	await client.sign_in()

	var elsewhere := FourXClient.new(ScriptedServer.new(), pack_of_the_game(), sessions, clock)
	assert_eq(_cost_for(elsewhere), 40.0)
	elsewhere.free()


func test_nothing_is_kept_of_a_server_without_an_address() -> void:
	var player := FourXClient.new(server, pack_of_the_game(), null, clock)
	add_child_autofree(player)
	assert_true((await player.sign_in()).ok)
	assert_eq(_cost_for(player), 10.0)
	assert_false(DirAccess.dir_exists_absolute(KEPT))


func test_a_folder_asks_for_no_pack() -> void:
	var player := FourXClient.new(line, FourXPackFolder.new(app_folder), sessions, clock)
	add_child_autofree(player)
	assert_true((await player.sign_in()).ok)

	assert_eq(line.sent_to(MANIFEST), [])
	assert_eq(_cost_for(player), 40.0)


## What the parts were made with is another pack's by then.
func test_the_parts_go_by_the_new_pack() -> void:
	_write_app_pack({"vip.json": null, "map.json": null, "signIn.json": null})
	restart()
	assert_eq(client.vip.last_level(), 0)
	assert_eq(client.map.size(), Vector2i(100, 100))

	await client.sign_in()
	assert_eq(client.vip.last_level(), 3)
	assert_eq(client.map.size(), Vector2i(5, 5))
	client.map.is_known()
	clock.advance(1)
	assert_string_contains(line.sent_to("height=3")[0].path, "width=3", "as much as it may ask for")
	server.set_vip_level(2)
	await client.daily_reward.claim()
	clock.advance(1)
	assert_true(client.vip.is_known())
	assert_eq(client.vip.level(), 2)


## The kind of server that a test only needs the address of.
class ScriptedServer:
	extends "support/scripted_connection.gd"


func _sign_in() -> void:
	@warning_ignore("missing_await")
	_keep_result()


func _keep_result() -> void:
	results.append(await client.sign_in())


func _cost() -> float:
	return _cost_for(client)


## It is known before signing in, too.
func _cost_for(player: FourXClient) -> float:
	return player.cost_of_training("guard", 1).resources["food"]


func _is_for_a_file(request: FourXConnection.Request) -> bool:
	return request.path.begins_with("/content/files/")


func _files_read() -> int:
	return line.sent.filter(_is_for_a_file).size()


## Cuts the line once this many files got through.
func _cut_after(files: int) -> void:
	var left := [files]
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if _is_for_a_file(request):
			left[0] -= 1
			line.is_cut = left[0] == 0
		return answer


## The file with the units, in which a guard costs this much.
func _units(cost: int) -> Array:
	var units: Array = ChangedPack.new(PACK_FOLDER).content_of(UNITS)
	units[0].trainCost.food = cost
	return units


func _pack_with_hidden(path: String) -> ChangedPack:
	var info := {"id": "4x-client-tests", "version": "2", "serverOnly": [path]}
	return ChangedPack.new(PACK_FOLDER, {"pack.json": info})


## The pack that the game comes with, in files like a real one.
func _write_app_pack(changes: Dictionary) -> void:
	Folders.remove(app_folder)
	DirAccess.make_dir_recursive_absolute(app_folder.path_join("buildings"))
	var files := ChangedPack.new(PACK_FOLDER, changes).read_files()
	for path: String in files:
		_write(app_folder.path_join(path), files[path].get_string_from_utf8())


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
