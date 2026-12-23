extends "pack_source.gd"
## The server's pack, with every file that its manifest names.

const PackManifest := preload("pack_manifest.gd")
const ReceivedPack := preload("received_pack.gd")

var manifest: PackManifest

## By key.
var _files: Dictionary[String, PackedByteArray]


func _init(named: PackManifest, files: Dictionary[String, PackedByteArray]) -> void:
	manifest = named
	_files = files


## The pack that `store` keeps. Null when it has none, and also when one file of it is missing or
## damaged, because a pack is used whole or not at all.
static func find_in(store: PackStore) -> ReceivedPack:
	var kept := store.find_manifest()
	if not kept:
		return null

	var files: Dictionary[String, PackedByteArray] = {}
	for key: String in kept.keys.values():
		files[key] = store.find_file(key)
		if files[key].is_empty():
			return null

	return ReceivedPack.new(kept, files)


## A kind is one file or a folder of them, like in `FourXPackFolder`. The paths of the manifest are
## in the order of their names already.
func read_kind(kind: String, problems: Array[String]) -> Variant:
	if kind + ".json" in manifest.keys:
		return _read_file(kind + ".json", problems)

	var entries: Array = []
	var paths := manifest.keys.keys().filter(
		func(path: String) -> bool: return path.begins_with(kind + "/")
	)
	for path: String in paths:
		var content: Variant = _read_file(path, problems)
		var listed: Array = content if content is Array else [content]
		entries.append_array(listed)
	if paths.is_empty():
		return null
	return entries


func _read_file(path: String, problems: Array[String]) -> Variant:
	var json := JSON.new()
	if json.parse(_files[manifest.keys[path]].get_string_from_utf8()) == OK:
		return json.data

	problems.append("%s of the server: %s" % [path, json.get_error_message()])
	return null
