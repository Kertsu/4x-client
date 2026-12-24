extends RefCounted
## What the server's pack consists of, as the server says it.

const JsonRecord := preload("../shared/json_record.gd")
const PackManifest := preload("pack_manifest.gd")

## A key becomes the name of a file on the phone, so nothing else may be in it.
const KEY_PATTERN := "^[0-9a-f]{64}\\z"

## The key of each file by its path in the pack, in the order of the paths. A key is the hash of the
## file. The paths come from outside too, so never open a file by one.
var keys: Dictionary[String, String] = {}
## The server's name for all of them together. It says it with its answers, too.
var pack_hash: String
## The answer as it was, to keep it.
var content: Dictionary


## What is wrong with it is added to `problems`.
static func of(answer: Dictionary, problems: Array[String]) -> PackManifest:
	var manifest := PackManifest.new()
	manifest.content = answer
	var files := JsonRecord.of(answer, "", problems).record("files")
	var paths := files.names()
	paths.sort()
	var is_key := RegEx.create_from_string(KEY_PATTERN)
	for path: String in paths:
		var key := files.text(path)
		if not is_key.search(key):
			problems.append("the key of %s is no hash" % path)
		manifest.keys[path] = key
	manifest.pack_hash = JsonRecord.of(answer, "", problems).text("hash")
	return manifest
