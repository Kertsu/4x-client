extends "session_store.gd"
## Keeps sessions on the phone, in the game's own folder.
##
## Only for development. The files are plain text and may end up in a backup, and whoever reads one
## can play as the player. A released game needs the phone's own store for secrets.

const JsonRecord := preload("../shared/json_record.gd")

const FOLDER := "user://4x_client/sessions"

var _folder: String


func _init(folder: String = FOLDER) -> void:
	_folder = folder


func find_session(address: String) -> Session:
	var path := _path_of(address)
	if not has_session(address):
		return null

	var problems: Array[String] = []
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(path))
	var saved := JsonRecord.of(json.data, path, problems)
	var session := Session.new()
	session.guest_secret = saved.text("guestSecret")
	session.refresh_token = saved.text("refreshToken")
	session.account_id = saved.text("accountId", "")
	session.base_id = saved.text("baseId")
	session.founding_key = saved.text("foundingKey")
	if not problems.is_empty():
		push_warning("4x-client can't read the stored session: %s" % problems[0])
		return null

	return session


func has_session(address: String) -> bool:
	return FileAccess.file_exists(_path_of(address))


func save_session(address: String, session: Session) -> void:
	DirAccess.make_dir_recursive_absolute(_folder)
	var content := {
		"guestSecret": session.guest_secret,
		"refreshToken": session.refresh_token,
		"accountId": session.account_id,
		"baseId": session.base_id,
		"foundingKey": session.founding_key,
	}

	# Written next to it first, so that a crash halfway or a full phone leaves the old one whole.
	var path := _path_of(address)
	var error := _write(path + ".new", JSON.stringify(content))
	if error == OK:
		error = DirAccess.rename_absolute(path + ".new", path)
	if error != OK:
		push_error("4x-client can't store the session: %s" % error_string(error))


func forget_session(address: String) -> void:
	if has_session(address):
		DirAccess.remove_absolute(_path_of(address))


## Godot doesn't always say when a disk is full, so it reads back what it wrote.
func _write(path: String, text: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()

	file.store_string(text)
	file.close()
	return OK if FileAccess.get_file_as_string(path) == text else ERR_FILE_CANT_WRITE


func _path_of(address: String) -> String:
	return _folder.path_join(address.uri_encode() + ".json")
