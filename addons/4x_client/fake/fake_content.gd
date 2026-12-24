extends RefCounted
## The pack as the fake server hands it out, by the engine's rules: what is for servers only is left
## out without a word. The keys aren't the engine's, which writes every file its own way first. Here
## a file goes out as it is, and its key is the hash of that.

const Answer := preload("../connection/answer.gd")
const JsonRecord := preload("../shared/json_record.gd")
const JsonText := preload("../shared/json_text.gd")
const PackSource := preload("../pack/pack_source.gd")
const Sha256 := preload("../shared/sha256.gd")

const FOUND := 200
const NOT_FOUND := 404

const MANIFEST_PATH := "/content/manifest"
const FILES_PATH := "/content/files/"

const INFO_FILE := "pack.json"
const JSON_FILE := ".json"

## What clients get. They never get `drops` and `shops`, which can hold chances that the pack hides,
## and what else lies in the folder is no part of the pack.
const KINDS: Array[String] = [
	"resources",
	"classDamage",
	"base",
	"profile",
	"time",
	"vip",
	"signIn",
	"chat",
	"notifications",
	"map",
	"matches",
	"buildings",
	"units",
	"encounters",
	"research",
	"items",
	"roles",
	"events",
	"quests",
	"store",
	"products",
]

## Its name for the whole pack, which goes along with every answer but a file.
var pack_hash: String

## The oldest app that may play, by platform, as the pack writes it.
var min_versions: Dictionary[String, String] = {}

var _manifest: Dictionary
## By key.
var _files: Dictionary[String, PackedByteArray] = {}


func _init(source: PackSource) -> void:
	var files := source.read_files()
	var problems: Array[String] = []
	var written := files[INFO_FILE].get_string_from_utf8() if INFO_FILE in files else "{}"
	var info := JsonRecord.of(JSON.parse_string(written), INFO_FILE, problems)
	var server_only := info.list("serverOnly", [])
	var oldest := info.record("minClientVersion", {})
	for platform: String in oldest.names():
		min_versions[platform] = oldest.text(platform)
	var shown := {
		"id": info.text("id", ""),
		"version": info.text("version", ""),
		"minClientVersion": min_versions,
	}
	files[INFO_FILE] = JsonText.of(shown).to_utf8_buffer()
	for problem: String in problems:
		push_error("The fake server can't read the pack: %s" % problem)

	var keys := {}
	for path: String in files:
		if path != INFO_FILE and (_kind_of(path) not in KINDS or path in server_only):
			continue
		keys[path] = Sha256.of(files[path])
		_files[keys[path]] = files[path]
	pack_hash = Sha256.of(JsonText.of(keys).to_utf8_buffer())
	_manifest = {
		"id": shown.id,
		"version": shown.version,
		"hash": pack_hash,
		"files": keys,
	}


## Null when `path` is about something else. `refusal` is why whoever asks isn't let in, or null. A
## file is for everybody, and so nobody has to say who they are.
func find_answer(path: String, refusal: Answer) -> Answer:
	if path.begins_with(FILES_PATH):
		return _answer_file(path.trim_prefix(FILES_PATH))
	if path == MANIFEST_PATH:
		return refusal if refusal else Answer.of(FOUND, JsonText.of(_manifest))
	return null


## Names the pack with every answer but a file, which caches may keep.
func sign(answer: Answer) -> Answer:
	if answer.bytes.is_empty():
		answer.pack_hash = pack_hash
	return answer


func _answer_file(key: String) -> Answer:
	if key not in _files:
		var refusal := {"error": "UNKNOWN_PACK_FILE", "message": "no file has this key"}
		return Answer.of(NOT_FOUND, JSON.stringify(refusal))

	var found := Answer.of(FOUND, _files[key].get_string_from_utf8())
	found.bytes = _files[key]
	return found


## `units` for `units.json` and for `units/guard.json`.
func _kind_of(path: String) -> String:
	return path.get_slice("/", 0).trim_suffix(JSON_FILE)
