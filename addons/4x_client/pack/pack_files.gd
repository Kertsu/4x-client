extends "pack_store.gd"
## Keeps the server's pack on the phone, in the game's own folder.
##
## The manifest is written last. So a phone that dies on the way still has the pack before it, and
## the files that were already read are here for the next try.

const JsonText := preload("../shared/json_text.gd")
const Sha256 := preload("../shared/sha256.gd")

const MANIFEST_FILE := "manifest.json"
const FILES_FOLDER := "files"

## Only of this server.
var _folder: String


func _init(folder: String, address: String) -> void:
	_folder = folder.path_join(address.uri_encode())


func find_manifest() -> PackManifest:
	var path := _folder.path_join(MANIFEST_FILE)
	if not FileAccess.file_exists(path):
		return null

	var problems: Array[String] = []
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(path))
	var content: Dictionary = json.data if json.data is Dictionary else {}
	var manifest := PackManifest.of(content, problems)
	if not problems.is_empty():
		push_warning("4x-client can't read the stored pack: %s" % problems[0])
		return null

	return manifest


func find_file(key: String) -> PackedByteArray:
	var path := _path_of(key)
	if not FileAccess.file_exists(path):
		return PackedByteArray()

	var bytes := FileAccess.get_file_as_bytes(path)
	return bytes if Sha256.of(bytes) == key else PackedByteArray()


func keep_file(key: String, bytes: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(_folder.path_join(FILES_FOLDER))
	return _write(_path_of(key), bytes)


func keep_manifest(manifest: PackManifest) -> bool:
	# Written next to it first, so that a crash halfway or a full phone leaves the old one whole.
	var path := _folder.path_join(MANIFEST_FILE)
	if not _write(path + ".new", JsonText.of(manifest.content).to_utf8_buffer()):
		return false
	if DirAccess.rename_absolute(path + ".new", path) != OK:
		return false

	for file: String in DirAccess.get_files_at(_folder.path_join(FILES_FOLDER)):
		if file.get_basename() not in manifest.keys.values():
			DirAccess.remove_absolute(_folder.path_join(FILES_FOLDER).path_join(file))
	return true


## Godot doesn't always say when a disk is full, so it reads back what it wrote.
func _write(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false

	file.store_buffer(bytes)
	file.close()
	return FileAccess.get_file_as_bytes(path) == bytes


func _path_of(key: String) -> String:
	return _folder.path_join(FILES_FOLDER).path_join(key + ".json")
