extends "pack_store.gd"
## Keeps the server's pack for as long as the client lives, for a server that doesn't live longer
## itself.

var _manifest: PackManifest
var _files: Dictionary[String, PackedByteArray] = {}


func find_manifest() -> PackManifest:
	return _manifest


func find_file(key: String) -> PackedByteArray:
	return _files.get(key, PackedByteArray())


func keep_file(key: String, bytes: PackedByteArray) -> bool:
	_files[key] = bytes
	return true


func keep_manifest(manifest: PackManifest) -> bool:
	_manifest = manifest
	for key: String in _files.keys():
		if key not in manifest.keys.values():
			_files.erase(key)
	return true
