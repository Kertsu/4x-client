extends GutTest
## The oldest app on the fake server. What the engine says is in `tests/scenarios/test_old_app.gd`.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const ChangedPack := preload("../support/changed_pack.gd")
const PACK_FOLDER := "res://tests/content"
const Request := preload("res://addons/4x_client/connection/request.gd")

var server: FourXFakeServer
var bells := 0


func before_each() -> void:
	server = FourXFakeServer.new(FourXPackFolder.new(PACK_FOLDER))
	bells = 0
	server.doorbell_rang.connect(func() -> void: bells += 1)


func test_says_what_the_engine_says() -> void:
	server.set_min_version(FourXApp.ANDROID, "1.4")
	assert_eq(bells, 1)
	var answer := await _ask("/accounts/me", "1.3")
	assert_eq(answer.status, 426)
	assert_eq(
		answer.body,
		{
			"error": "CLIENT_UPDATE_REQUIRED",
			"message": "this game needs android app version 1.4 or later",
			"platform": "android",
			"minVersion": "1.4",
		}
	)
	assert_ne(answer.pack_hash, "")
	assert_eq((await _ask("/accounts/me", "1.4")).status, 401)


## The engine looks at the app before it does anything else.
func test_goes_before_a_busy_server() -> void:
	server.set_min_version(FourXApp.ANDROID, "1.4")
	server.is_busy = true
	assert_eq((await _ask("/accounts/me", "1.3")).status, 426)
	assert_eq((await _ask("/content/manifest", "1.3")).status, 503)


func test_takes_some_routes_from_any_app() -> void:
	server.set_min_version(FourXApp.ANDROID, "1.4")
	var key: String = server._content._files.keys()[0]
	assert_eq((await _ask("/content/files/" + key, "1.3")).status, 200)
	for path: String in [
		"/accounts/me/deletion/", "/content/files", "/content/files/a/b", "/CONTENT/manifest"
	]:
		assert_eq((await _ask(path, "1.3")).status, 426, path)


func test_the_pack_says_it_too() -> void:
	var info := {"id": "4x-client-tests", "version": "2", "minClientVersion": {"android": "3"}}
	server.set_min_version(FourXApp.IOS, "9")
	server.update_pack(ChangedPack.new(PACK_FOLDER, {"pack.json": info}))
	var refused := await _ask("/accounts/me", "2.9")
	assert_eq(str(refused.body.get("minVersion")), "3")
	assert_eq((await _ask("/accounts/me", "2.9", FourXApp.IOS)).status, 401, "it starts over")

	server.set_min_version(FourXApp.ANDROID, "")
	assert_eq((await _ask("/accounts/me", "2.9")).status, 401)


func test_a_mistake_changes_nothing() -> void:
	server.set_min_version(FourXApp.ANDROID, "1.4")
	server.set_min_version(FourXApp.ANDROID, "v2")
	assert_push_error('"v2" is no version')
	server.set_min_version(FourXApp.OTHER, "2")
	assert_push_error("there is no platform other")
	assert_eq((await _ask("/accounts/me", "1.4")).status, 401)
	assert_eq(bells, 1)


func test_says_what_is_wrong_in_the_pack() -> void:
	var info := {"id": "4x-client-tests", "version": "2", "minClientVersion": {"ios": "beta"}}
	server.update_pack(ChangedPack.new(PACK_FOLDER, {"pack.json": info}))
	assert_push_error('minClientVersion: "beta" is no version')


## The engine doesn't start with any of these.
func test_says_so_when_the_pack_has_no_texts_there() -> void:
	for wrong: Variant in ["1.4", {"android": 1.4}]:
		var info := {"id": "4x-client-tests", "version": "2", "minClientVersion": wrong}
		server.update_pack(ChangedPack.new(PACK_FOLDER, {"pack.json": info}))
	assert_push_error("minClientVersion should be an object")
	assert_push_error("minClientVersion.android should be a text")
	assert_push_error("android has none")
	assert_eq((await _ask("/accounts/me", "1")).status, 401)


func _ask(path: String, version: String, platform: String = FourXApp.ANDROID) -> Answer:
	var request := Request.read(path)
	request.app = FourXApp.new(platform, version)
	return await server.send(request)
