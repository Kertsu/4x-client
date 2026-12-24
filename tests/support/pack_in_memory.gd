extends "res://addons/4x_client/pack/pack_source.gd"
## A content pack written in a test.

var _kinds: Dictionary


func _init(kinds: Dictionary) -> void:
	_kinds = kinds


func read_kind(kind: String, _problems: Array[String]) -> Variant:
	return _kinds.get(kind)


func read_files() -> Dictionary[String, PackedByteArray]:
	var files: Dictionary[String, PackedByteArray] = {}
	for kind: String in _kinds:
		files[kind + ".json"] = JSON.stringify(_kinds[kind]).to_utf8_buffer()
	return files
