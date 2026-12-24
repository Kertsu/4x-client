extends GutTest

const HandClock := preload("../support/hand_clock.gd")
const Line := preload("../support/line.gd")
const SessionMemory := preload("res://addons/4x_client/session/session_memory.gd")

const SETTING := FourXApp.VERSION_SETTING

var version_before: String


func before_each() -> void:
	version_before = ProjectSettings.get_setting(SETTING)


func after_each() -> void:
	ProjectSettings.set_setting(_setting_for_this_system(), null)
	ProjectSettings.set_setting(SETTING, version_before)


func test_is_the_project_on_this_machine() -> void:
	ProjectSettings.set_setting(SETTING, " 1.4.2 ")
	var app := FourXApp.of_this_game()
	assert_eq([app.platform, app.version], [FourXApp.OTHER, "1.4.2"], "tests run on a computer")
	assert_true(app.has_readable_version())


## Godot lets a project have another value for one system.
func test_goes_by_a_version_for_this_system_only() -> void:
	ProjectSettings.set_setting(_setting_for_this_system(), "9.8")
	assert_eq(FourXApp.of_this_game().version, "9.8")


## No game sets it, so every one relies on this.
func test_a_client_says_it_by_itself() -> void:
	ProjectSettings.set_setting(SETTING, "7.6.5")
	var clock := HandClock.new()
	var folder := FourXPackFolder.new("res://tests/content")
	var line := Line.new(FourXFakeServer.new(folder, clock), clock)
	var client := FourXClient.new(line, folder, SessionMemory.new(), clock)
	add_child_autofree(client)
	assert_true((await client.sign_in()).ok)
	assert_gt(line.sent.size(), 1)
	for request: FourXConnection.Request in line.sent:
		assert_eq([request.app.platform, request.app.version], [FourXApp.OTHER, "7.6.5"])


func test_a_project_can_have_no_version() -> void:
	ProjectSettings.set_setting(SETTING, "")
	assert_false(FourXApp.of_this_game().has_readable_version())


## As Godot calls them in `OS.get_name()`.
func test_knows_the_platforms_that_have_an_oldest_version() -> void:
	assert_eq(FourXApp.PLATFORMS, {"iOS": "ios", "Android": "android", "Web": "web"})


func _setting_for_this_system() -> String:
	return "%s.%s" % [SETTING, OS.get_name().to_lower()]
