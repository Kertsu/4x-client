extends GutTest

const Folders := preload("../support/folders.gd")
const PackFiles := preload("res://addons/4x_client/pack/pack_files.gd")
const PackManifest := preload("res://addons/4x_client/pack/pack_manifest.gd")
const Sha256 := preload("res://addons/4x_client/shared/sha256.gd")

const FOLDER := "user://test_pack_files"
const ADDRESS := "https://play.example.com:8443"

var store: PackFiles


func before_each() -> void:
	Folders.remove(FOLDER)
	store = PackFiles.new(FOLDER, ADDRESS)


func after_each() -> void:
	Folders.remove(FOLDER)


func test_has_nothing_at_first() -> void:
	assert_null(store.find_manifest())
	assert_eq(store.find_file("0".repeat(64)), PackedByteArray())


func test_finds_what_was_kept_after_a_restart() -> void:
	var key := _keep_file("[1.50]")
	assert_true(store.keep_manifest(_manifest({"units.json": key})))

	var restarted := PackFiles.new(FOLDER, ADDRESS)
	assert_eq(restarted.find_manifest().keys, {"units.json": key})
	assert_eq(restarted.find_file(key).get_string_from_utf8(), "[1.50]")
	assert_null(PackFiles.new(FOLDER, "https://other.example.com").find_manifest())


func test_drops_the_files_that_the_new_manifest_does_not_name() -> void:
	var stays := _keep_file("[1]")
	var goes := _keep_file("[2]")
	store.keep_manifest(_manifest({"units.json": stays, "items.json": goes}))
	assert_ne(store.find_file(goes), PackedByteArray())

	store.keep_manifest(_manifest({"units.json": stays}))
	assert_ne(store.find_file(stays), PackedByteArray())
	assert_eq(store.find_file(goes), PackedByteArray())
	assert_eq(DirAccess.get_files_at(_folder().path_join("files")).size(), 1)


## The phone died while the next manifest was being written.
func test_half_a_manifest_does_not_count() -> void:
	var key := _keep_file("[1]")
	store.keep_manifest(_manifest({"units.json": key}))
	_write("manifest.json.new", '{"files": {"uni')

	assert_eq(store.find_manifest().keys, {"units.json": key})


func test_a_file_that_was_changed_is_not_there() -> void:
	var key := _keep_file("[1]")
	_write("files/%s.json" % key, "[1")
	assert_eq(store.find_file(key), PackedByteArray())

	_keep_file("[1]")
	assert_ne(store.find_file(key), PackedByteArray())


func test_a_manifest_that_was_changed_is_not_there() -> void:
	DirAccess.make_dir_recursive_absolute(_folder())
	for text: String in ["", "[]", '{"files": {"units.json": "../../units"}}']:
		_write("manifest.json", text)
		assert_null(store.find_manifest())
		assert_push_warning("can't read the stored pack")


## A file stands where the folder should be, like a phone that takes no more.
func test_says_when_it_can_not_write() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var blocked := FileAccess.open(_folder(), FileAccess.WRITE)
	blocked.close()

	assert_false(store.keep_file("0".repeat(64), "[1]".to_utf8_buffer()))
	assert_false(store.keep_manifest(_manifest({})))
	assert_engine_error("Could not create directory")


## Nothing may be written over the old manifest before the new one is whole.
func test_a_manifest_that_can_not_be_written_leaves_the_old_one() -> void:
	var before := _keep_file("[1]")
	var after := _keep_file("[2]")
	store.keep_manifest(_manifest({"units.json": before}))
	_keep_file("[2]")
	DirAccess.make_dir_absolute(_folder().path_join("manifest.json.new"))

	assert_false(store.keep_manifest(_manifest({"units.json": after})))
	assert_eq(store.find_manifest().keys, {"units.json": before})
	assert_ne(store.find_file(before), PackedByteArray())


## The engine reads the files of a folder by their names, in whatever order a manifest has them.
func test_goes_through_a_folder_by_name() -> void:
	var manifest := _manifest({"b/20.json": "0".repeat(64), "b/10.json": "1".repeat(64)})
	assert_eq(manifest.keys.keys(), ["b/10.json", "b/20.json"])


func test_hashes_like_everybody_else() -> void:
	assert_eq(
		Sha256.of("abc".to_utf8_buffer()),
		"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
	)
	assert_eq(
		Sha256.of(PackedByteArray()),
		"e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
	)


func _keep_file(text: String) -> String:
	var bytes := text.to_utf8_buffer()
	assert_true(store.keep_file(Sha256.of(bytes), bytes))
	return Sha256.of(bytes)


func _manifest(files: Dictionary) -> PackManifest:
	return PackManifest.of({"id": "a", "hash": "0".repeat(64), "files": files}, [])


func _folder() -> String:
	return FOLDER.path_join(ADDRESS.uri_encode())


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(_folder().path_join(path), FileAccess.WRITE)
	file.store_string(text)
	file.close()
