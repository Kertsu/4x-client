extends "scenario_test.gd"
## An app that is older than the server's pack allows. The first pack takes Android from 1.4 on, and
## the next one from 1.10.0 on.

const NEXT_PACK := "res://tests/content_with_higher_floor"

## The oldest version that the client told, once for every time.
var told: Array[String]


func pack_folder() -> String:
	return "res://tests/content_with_floor"


func make_client() -> FourXClient:
	var made := super()
	made.app = FourXApp.new(FourXApp.ANDROID, "1.9.9")
	made.update_required.connect(func(min_version: String) -> void: told.append(min_version))
	return made


func before_each() -> void:
	told = []
	await super()


func test_a_new_player_with_an_old_app() -> void:
	client.app.version = "1.3.9"
	assert_eq((await client.sign_in()).reason, "CLIENT_UPDATE_REQUIRED")
	await pass_time(0)
	assert_eq(told, ["1.4"], "as the pack writes it")
	assert_eq((await client.account.delete()).reason, "CLIENT_UPDATE_REQUIRED")

	# The player has updated.
	restart()
	assert_true((await client.sign_in()).ok)
	assert_eq(told.size(), 1)


func test_a_newer_pack_refuses_an_app_that_plays() -> void:
	await client.sign_in()
	assert_true((await client.upgrade("farm")).ok)
	await update_pack(NEXT_PACK)
	assert_eq((await client.upgrade("hall")).reason, "CLIENT_UPDATE_REQUIRED")
	await pass_time(0)
	assert_eq(told, ["1.10.0"])
	assert_true(client.is_signed_in())
	await pass_time(60)
	assert_eq(client.level_of("farm"), 1)
	assert_eq((await client.account.keep()).reason, "CLIENT_UPDATE_REQUIRED")

	restart()
	client.app.version = "1.10+321"
	assert_true((await client.sign_in()).ok)
	assert_eq(client.level_of("farm"), 1)
	assert_true((await client.upgrade("hall")).ok, "the refused one never ran")
	assert_eq([told.size(), ended], [1, []])


## The token has run out by then, and the server gives the next one to any app.
func test_an_old_app_can_have_the_account_deleted() -> void:
	await client.sign_in()
	await update_pack(NEXT_PACK)
	restart()
	assert_eq((await client.sign_in()).reason, "CLIENT_UPDATE_REQUIRED")
	await pass_time(0)
	await sleep_days(1)
	assert_true((await client.account.delete()).ok)
	assert_eq((await client.sign_in()).reason, "CLIENT_UPDATE_REQUIRED")
	assert_eq([told.size(), ended], [1, []])

	restart()
	client.app.version = "2"
	assert_true((await client.sign_in()).ok)
	client.account.is_to_be_deleted()
	await pass_time(0)
	assert_true(client.account.is_to_be_deleted())


func test_which_apps_are_too_old() -> void:
	await update_pack(NEXT_PACK)
	var apps := {
		FourXApp.ANDROID:
		["1.9.9", "1.09.99999999999999999999", "0", "1.10", "1.010.0", "1.10.0+1", "2", ""],
		FourXApp.IOS: ["1.99", "2.0.0.0", "10"],
		"iOS": ["1"],
		FourXApp.WEB: ["0.1"],
		FourXApp.OTHER: ["0.1"],
		"toaster": ["0.1"],
	}
	for platform: String in apps:
		for version: String in apps[platform]:
			await _ask(RequestScript.read("/accounts/me"), FourXApp.new(platform, version))


## Nobody is signed in here, so whatever takes any app says that.
func test_what_the_server_takes_from_any_app() -> void:
	var token := {"refreshToken": "nobody has this one"}
	for request: RequestScript in [
		RequestScript.read("/content/manifest"),
		RequestScript.read("/content/files/" + "0".repeat(64)),
		RequestScript.read("/content/files/"),
		RequestScript.read("/content/manifest/"),
		RequestScript.action("/auth/refresh", token, ""),
		RequestScript.action("/accounts/me/deletion", null, ""),
		RequestScript.action("/accounts/me/deletion", null, "", RequestScript.DELETE),
		RequestScript.read("/accounts/me/bases"),
		RequestScript.action("/bases", null, "a key"),
		RequestScript.read("/map?worldId=nobody&x=0&y=0&width=1&height=1"),
		RequestScript.read("/no/such/thing"),
	]:
		await _ask(request, FourXApp.new(FourXApp.ANDROID, "1"))


func _ask(request: RequestScript, app: FourXApp) -> void:
	request.app = app
	await line.send(request)
