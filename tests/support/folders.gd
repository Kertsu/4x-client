extends RefCounted
## Folders that a test writes to.


## Takes a folder away with everything in it. It has to be the test's own, under `user://test_`.
static func remove(folder: String) -> void:
	assert(folder.begins_with("user://test_"), "not a folder of a test")
	if not DirAccess.dir_exists_absolute(folder):
		return

	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for child: String in DirAccess.get_directories_at(folder):
		remove(folder.path_join(child))
	DirAccess.remove_absolute(folder)
