class_name FourXPackFolder
extends "pack_source.gd"
## A content pack in the game's own files: the same folder the engine is started with.

var _folder: String


func _init(folder: String) -> void:
	_folder = folder


## A kind is one file, [code]buildings.json[/code], or a folder of them, [code]buildings/[/code].
func read_kind(kind: String, problems: Array[String]) -> Variant:
	var folder := _folder.path_join(kind)
	if DirAccess.dir_exists_absolute(folder):
		return _read_folder(folder, problems)

	var file := folder + ".json"
	return _read_file(file, problems) if FileAccess.file_exists(file) else null


## Every file holds one entry or a list of them. The engine puts them in the order of their names.
func _read_folder(folder: String, problems: Array[String]) -> Array:
	var names := DirAccess.get_files_at(folder)
	names.sort()

	var entries: Array = []
	for name: String in names:
		if name.begins_with("."):
			continue
		var content: Variant = _read_file(folder.path_join(name), problems)
		var listed: Array = content if content is Array else [content]
		entries.append_array(listed)

	return entries


func _read_file(path: String, problems: Array[String]) -> Variant:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) == OK:
		return json.data

	# Godot counts lines from 0.
	problems.append("%s:%d: %s" % [path, json.get_error_line() + 1, json.get_error_message()])
	return null
