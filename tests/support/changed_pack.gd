extends "res://addons/4x_client/pack/pack_source.gd"
## The pack in a folder, with some of its files changed. Like a newer version of it on the server.

const PackManifest := preload("res://addons/4x_client/pack/pack_manifest.gd")
const ReceivedPack := preload("res://addons/4x_client/pack/received_pack.gd")
const Sha256 := preload("res://addons/4x_client/shared/sha256.gd")

var _files: Dictionary[String, PackedByteArray]


## `changes` has the new content of files by their path. Null takes a file away.
func _init(folder: String, changes: Dictionary = {}) -> void:
	_files = FourXPackFolder.new(folder).read_files()
	for path: String in changes:
		if changes[path] == null:
			_files.erase(path)
		else:
			_files[path] = JSON.stringify(changes[path]).to_utf8_buffer()


func content_of(path: String) -> Variant:
	return JSON.parse_string(_files[path].get_string_from_utf8())


## Makes every number in the pack one bigger.
func raise_all_numbers() -> void:
	for path: String in _files:
		_files[path] = JSON.stringify(_raised(content_of(path))).to_utf8_buffer()


func read_files() -> Dictionary[String, PackedByteArray]:
	return _files.duplicate()


func read_kind(kind: String, problems: Array[String]) -> Variant:
	var manifest := PackManifest.new()
	var by_key: Dictionary[String, PackedByteArray] = {}
	var paths := _files.keys()
	paths.sort()
	for path: String in paths:
		manifest.keys[path] = Sha256.of(_files[path])
		by_key[manifest.keys[path]] = _files[path]
	return ReceivedPack.new(manifest, by_key).read_kind(kind, problems)


func _raised(value: Variant) -> Variant:
	if value is float:
		return value + 1
	if value is Array:
		var list: Array = value
		return list.map(_raised)
	if value is Dictionary:
		var fields: Dictionary = value
		var raised := {}
		for name: String in fields:
			raised[name] = _raised(fields[name])
		return raised
	return value
