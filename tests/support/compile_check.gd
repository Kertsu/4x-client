extends GutHookScript
## Ends the run before the first test when a script doesn't compile. A test that uses it could wait
## forever otherwise, with the reason far above.

const FOLDERS: Array[String] = ["res://addons/4x_client", "res://samples", "res://tests"]


func run() -> void:
	for folder: String in FOLDERS:
		if not _do_all_compile(folder):
			abort()


func _do_all_compile(folder: String) -> bool:
	var is_fine := true
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "gd":
			var script: GDScript = load(folder.path_join(file))
			is_fine = script and _compiles(script) and is_fine
	for child: String in DirAccess.get_directories_at(folder):
		is_fine = _do_all_compile(folder.path_join(child)) and is_fine

	return is_fine


## A script that is there to be extended can never be instantiated, whether it is broken or not. So
## it is compiled once more to tell.
func _compiles(script: GDScript) -> bool:
	return script.can_instantiate() or (script.is_abstract() and script.reload(true) == OK)
