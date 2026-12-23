extends GutTest

const Pack := preload("res://addons/4x_client/pack/pack.gd")

const FOLDER := "user://test_pack_folder"

var problems: Array[String]


func before_each() -> void:
	problems = []
	DirAccess.make_dir_recursive_absolute(FOLDER.path_join("buildings"))


func after_each() -> void:
	for folder: String in [FOLDER.path_join("buildings"), FOLDER]:
		var opened := DirAccess.open(folder)
		opened.include_hidden = true
		for file: String in opened.get_files():
			opened.remove(file)
		DirAccess.remove_absolute(folder)


func test_reads_a_kind_from_one_file() -> void:
	_write("units.json", '[{"id": "guard"}]')

	assert_eq(_read_list("units"), [{"id": "guard"}])
	assert_eq(problems, [])


func test_joins_the_files_of_a_folder_in_the_order_of_their_names() -> void:
	_write("buildings/20-farm.json", '{"id": "farm"}')
	_write("buildings/10-first.json", '[{"id": "hall"}, {"id": "barracks"}]')
	_write("buildings/.hidden.json", "not for the pack")

	assert_eq(_read_list("buildings"), [{"id": "hall"}, {"id": "barracks"}, {"id": "farm"}])
	assert_eq(problems, [])


func test_gives_null_for_a_kind_the_pack_does_not_have() -> void:
	assert_true(_read("units") == null)
	assert_eq(problems, [])


func test_names_the_file_and_line_it_can_not_read() -> void:
	_write("units.json", '[\n{"id" "guard"}\n]')

	assert_true(_read("units") == null)
	assert_string_starts_with(problems[0], FOLDER + "/units.json:2: ")


func test_reads_the_whole_pack_the_engine_reads() -> void:
	var pack := Pack.new(FourXPackFolder.new("res://tests/content"))

	assert_eq(pack.problems, [])
	assert_eq(pack.resources.keys(), ["food", "wood", "planks", "gems"])
	assert_eq(
		pack.buildings.keys(),
		[
			"hall",
			"farm",
			"woodcutter",
			"sawmill",
			"barracks",
			"storehouse",
			"signpost",
			"monument",
			"watchtower",
		]
	)
	assert_eq(pack.units.keys(), ["guard", "archer", "carrier", "lookout"])
	assert_eq(
		pack.items.keys(),
		[
			"permit",
			"food-crate",
			"speed-up",
			"build-speed-up",
			"training-speed-up",
			"builder",
			"foreman",
			"shield",
			"war-drum",
			"herald",
			"plain-picture",
			"laurel-frame",
			"name-tag",
			"medal",
			"lucky-box",
		]
	)


func _read(kind: String) -> Variant:
	return FourXPackFolder.new(FOLDER).read_kind(kind, problems)


func _read_list(kind: String) -> Array:
	return _read(kind)


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(FOLDER.path_join(path), FileAccess.WRITE)
	file.store_string(content)
	file.close()
