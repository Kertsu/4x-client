extends GutTest

const DependencyRules := preload("dependency_rules.gd")

const ADDON := DependencyRules.ADDON
const SAMPLES := "res://samples/"


func test_the_addon_keeps_to_its_architecture() -> void:
	var scripts := _scripts_in(ADDON)
	assert_gt(scripts.size(), 30, "finds the scripts at all")

	for path: String in scripts:
		var problems := DependencyRules.problems_in_addon(path, _read(path))
		assert_eq(problems, [], path)


func test_samples_use_only_what_every_game_can() -> void:
	var scripts := _scripts_in(SAMPLES)
	assert_gt(scripts.size(), 0, "finds the scripts at all")

	for path: String in scripts:
		var problems := DependencyRules.problems_in_sample(path, _read(path))
		assert_eq(problems, [], path)


func test_every_exception_is_still_needed() -> void:
	for script: String in DependencyRules.ADAPTERS:
		var names := DependencyRules._names_in(_read(ADDON + script))
		for engine_class: String in DependencyRules.ADAPTERS[script]:
			assert_has(names, engine_class, script)


func test_notices_what_is_not_allowed() -> void:
	var cases := {
		'const Keeper := preload("../base/base_keeper.gd")':
		"pack/pack.gd uses base/base_keeper.gd",
		'extends "../fake/economy.gd"': "pack/pack.gd uses fake/economy.gd",
		"var server: FourXFakeServer": "pack/pack.gd uses fake/four_x_fake_server.gd",
		'const Screen := preload("res://samples/base_screen/base_screen.gd")':
		"pack/pack.gd uses res://samples/base_screen/base_screen.gd, which is not part of the add-on",
		"extends Node": "pack/pack.gd uses Godot's Node",
		"	return Time.get_ticks_msec()": "pack/pack.gd uses Godot's Time",
		"	OS.delay_msec(5)": "pack/pack.gd uses Godot's OS",
		'	FileAccess.open("user://a", FileAccess.READ)': "pack/pack.gd uses Godot's FileAccess",
		"	var http := HTTPRequest.new()": "pack/pack.gd uses Godot's HTTPRequest",
		'	load("res://a.gd").new()': "pack/pack.gd loads a script this check can't see",
	}

	for source: String in cases:
		var problems := DependencyRules.problems_in_addon(ADDON + "pack/pack.gd", source)
		assert_eq(problems, [cases[source]], source)


func test_notices_an_adapter_that_the_client_did_not_pick() -> void:
	var source := 'const SystemClock := preload("../time/system_clock.gd")'
	var problems := DependencyRules.problems_in_addon(ADDON + "base/base_keeper.gd", source)

	assert_eq(problems, ["base/base_keeper.gd picks time/system_clock.gd itself"])


func test_notices_a_folder_without_rules() -> void:
	var problems := DependencyRules.problems_in_addon(
		ADDON + "rally/rally.gd", "extends RefCounted"
	)
	assert_eq(problems, ["rally/rally.gd: the folder rally has no rules yet"])


func test_notices_a_sample_that_reaches_inside() -> void:
	var source := 'const Courier := preload("res://addons/4x_client/connection/courier.gd")'
	var problems := DependencyRules.problems_in_sample(SAMPLES + "a/a.gd", source)

	assert_eq(problems[0], "a.gd uses connection/courier.gd")


func test_does_not_mind_comments_and_texts() -> void:
	var source := '## Not a Node, and no Time.\nvar name := "HTTPRequest # OS"  # nor FileAccess\n'
	assert_eq(DependencyRules.problems_in_addon(ADDON + "pack/pack.gd", source), [])


func _scripts_in(folder: String) -> Array[String]:
	var scripts: Array[String] = []
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "gd":
			scripts.append(folder.path_join(file))
	for child: String in DirAccess.get_directories_at(folder):
		scripts.append_array(_scripts_in(folder.path_join(child)))
	return scripts


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)
