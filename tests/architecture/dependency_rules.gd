extends RefCounted
## Finds dependencies that the architecture doesn't allow. GDScript itself allows all of them.
##
## See docs/architecture.md for the reasons. A folder that isn't here yet has to be added, with what
## it may use.

const ADDON := "res://addons/4x_client/"

## The scripts right in the add-on's folder: the client itself.
const CLIENT := ""

## The folders that the scripts of a folder may use, besides their own.
const FOLDERS := {
	"shared": [],
	"time": [],
	"pack": ["shared"],
	"connection": ["shared", "time"],
	"live": ["time", "connection"],
	"content": ["shared", "time", "pack", "connection"],
	"base": ["shared", "time", "connection"],
	"part": ["shared", "time", "connection", "base"],
	"daily_reward": ["shared", "time", "pack", "part"],
	"quest": ["shared", "time", "pack", "part", "order"],
	"map": ["shared", "time", "pack", "connection", "base", "part"],
	"vip": ["shared", "time", "pack", "part"],
	"store": ["shared", "time", "pack", "base", "part", "order", "vip"],
	"march": ["shared", "base", "order", "pack", "part", "vip"],
	"formation": ["shared", "connection", "base", "order", "pack", "part", "march"],
	"event": ["shared", "time", "connection", "pack", "base", "part", "order", "profile"],
	"prize": ["shared", "base", "part"],
	"report": ["shared", "base", "part"],
	"order": ["base", "pack"],
	"building": ["base", "order", "pack"],
	"training": ["base", "order", "pack"],
	"healing": ["base", "order", "pack"],
	"research": ["base", "order", "pack"],
	"item": ["shared", "base", "order", "pack"],
	"role": ["base", "order", "pack"],
	"rename": ["base", "order", "pack"],
	"profile": ["shared", "time", "pack", "connection", "base", "part", "order", "rename", "vip"],
	"alliance":
	["shared", "time", "pack", "connection", "live", "base", "part", "order", "rename", "profile"],
	"chat":
	[
		"shared",
		"pack",
		"connection",
		"base",
		"part",
		"order",
		"rename",
		"vip",
	],
	"drop": ["shared", "connection", "pack", "part"],
	"account": ["shared", "connection", "part"],
	"session": ["shared", "connection"],
	"fake":
	[
		"shared",
		"time",
		"pack",
		"connection",
		"base",
		"march",
		"formation",
		"order",
		"building",
		"training",
		"healing",
		"research",
		"item",
		"role",
		"rename",
		"alliance",
		"chat",
	],
	CLIENT:
	[
		"shared",
		"time",
		"pack",
		"connection",
		"live",
		"content",
		"base",
		"part",
		"daily_reward",
		"quest",
		"map",
		"store",
		"march",
		"formation",
		"event",
		"prize",
		"report",
		"order",
		"building",
		"training",
		"healing",
		"research",
		"item",
		"role",
		"rename",
		"profile",
		"alliance",
		"chat",
		"vip",
		"drop",
		"account",
		"session",
	],
}

## The only classes of Godot that rules and state may use. They touch nothing outside.
const HARMLESS := ["RefCounted", "JSON", "RegEx"]

## The scripts that do touch something, and what they use for it.
const ADAPTERS := {
	"four_x_client.gd": ["Node"],
	"connection/four_x_app.gd": ["OS", "ProjectSettings"],
	"connection/four_x_http_connection.gd":
	["HTTPRequest", "HTTPClient", "Node", "SceneTree", "Engine"],
	"connection/web_socket_line.gd": ["WebSocketPeer", "Node", "SceneTree", "Engine", "WeakRef"],
	"pack/four_x_pack_folder.gd": ["DirAccess", "FileAccess"],
	"pack/pack_files.gd": ["DirAccess", "FileAccess"],
	"session/session_files.gd": ["DirAccess", "FileAccess"],
	"shared/iso_time.gd": ["Time"],
	"shared/secret.gd": ["Crypto", "Marshalls"],
	"shared/sha256.gd": ["HashingContext"],
	"shared/uuid.gd": ["Crypto"],
	"time/system_clock.gd": ["Time", "SceneTree", "Engine"],
}

## Adapters that only the client picks, for everybody. The fake server does so for itself.
const PICKED_BY_THE_CLIENT := ["time/system_clock.gd", "session/session_files.gd"]
const PICKERS := ["four_x_client.gd", "fake/four_x_fake_server.gd"]


## What is wrong in the script at `path`, one line for each problem.
static func problems_in_addon(path: String, source: String) -> Array[String]:
	var problems: Array[String] = []
	var script := path.trim_prefix(ADDON)
	var folder := script.get_base_dir()
	if folder not in FOLDERS:
		problems.append("%s: the folder %s has no rules yet" % [script, folder])
		return problems

	var allowed_folders: Array = FOLDERS[folder]
	for used: String in _used_scripts(path, source):
		var used_script := used.trim_prefix(ADDON)
		var used_folder := used_script.get_base_dir()
		if not used.begins_with(ADDON):
			problems.append("%s uses %s, which is not part of the add-on" % [script, used])
		elif used_folder != folder and used_folder not in allowed_folders:
			problems.append("%s uses %s" % [script, used_script])
		elif used_script in PICKED_BY_THE_CLIENT and script not in PICKERS:
			problems.append("%s picks %s itself" % [script, used_script])

	var allowed_classes: Array = HARMLESS + ADAPTERS.get(script, [])
	for name: String in _names_in(source):
		if name in ["load", "ResourceLoader"]:
			problems.append("%s loads a script this check can't see" % script)
		elif ClassDB.class_exists(name) and name not in allowed_classes:
			problems.append("%s uses Godot's %s" % [script, name])

	return problems


## A sample gets by with the classes that every game can see.
static func problems_in_sample(path: String, source: String) -> Array[String]:
	var problems: Array[String] = []
	for used: String in _used_scripts(path, source):
		var is_public := used.get_file().begins_with("four_x_")
		if used.begins_with(ADDON) and not is_public:
			problems.append("%s uses %s" % [path.get_file(), used.trim_prefix(ADDON)])
	if source.contains(ADDON.trim_suffix("/")):
		problems.append("%s reaches into the add-on's folder" % path.get_file())

	return problems


## The scripts a script refers to: by path, or by the name they have in the whole project.
static func _used_scripts(path: String, source: String) -> Array[String]:
	var used: Array[String] = []
	var by_path := RegEx.create_from_string('(?:preload\\(|extends )"([^"]+)"')
	for found: RegExMatch in by_path.search_all(source):
		var file := found.get_string(1)
		used.append(
			(
				file
				if file.begins_with("res://")
				else path.get_base_dir().path_join(file).simplify_path()
			)
		)

	var names := _names_in(source)
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		var named: String = entry["class"]
		var named_path: String = entry["path"]
		if named in names and named_path != path:
			used.append(named_path)

	return used


## Every name in the code, once. Comments and texts don't count.
static func _names_in(source: String) -> Array[String]:
	var texts_and_comments := RegEx.create_from_string(
		"\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'|#[^\\n]*"
	)
	var code := texts_and_comments.sub(source, " ", true)

	var names: Array[String] = []
	for found: RegExMatch in RegEx.create_from_string("[A-Za-z_]\\w*").search_all(code):
		if found.get_string() not in names:
			names.append(found.get_string())
	return names
