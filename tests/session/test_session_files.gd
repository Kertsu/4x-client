extends GutTest

const Session := preload("res://addons/4x_client/session/session.gd")
const SessionFiles := preload("res://addons/4x_client/session/session_files.gd")
const SessionMemory := preload("res://addons/4x_client/session/session_memory.gd")
const SessionStore := preload("res://addons/4x_client/session/session_store.gd")

const FOLDER := "user://test_sessions"
const ADDRESS := "https://play.example.com:8443"

var sessions: SessionFiles


func before_each() -> void:
	sessions = SessionFiles.new(FOLDER)


func after_each() -> void:
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)


func test_finds_what_was_saved_after_a_restart() -> void:
	var session := Session.new()
	session.refresh_token = "refresh-1"
	session.account_id = "account-1"
	session.base_id = "base-1"
	sessions.save_session(ADDRESS, session)

	var found := SessionFiles.new(FOLDER).find_session(ADDRESS)
	assert_eq(found.guest_secret, session.guest_secret)
	assert_eq(found.refresh_token, "refresh-1")
	assert_eq(found.account_id, "account-1")
	assert_eq(found.base_id, "base-1")
	assert_eq(found.founding_key, session.founding_key)


## It is empty until the server has said it, and wasn't there in the first files.
func test_reads_a_file_without_an_account() -> void:
	sessions.save_session(ADDRESS, _session_with("secret"))
	var path := FOLDER.path_join(DirAccess.get_files_at(FOLDER)[0])
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	content.erase("accountId")
	var older := FileAccess.open(path, FileAccess.WRITE)
	older.store_string(JSON.stringify(content))
	older.close()

	assert_eq(sessions.find_session(ADDRESS).refresh_token, "secret")
	assert_eq(sessions.find_session(ADDRESS).account_id, "")


func test_keeps_one_for_every_server() -> void:
	sessions.save_session(ADDRESS, _session_with("here"))
	sessions.save_session("http://127.0.0.1:3000", _session_with("there"))

	assert_eq(sessions.find_session(ADDRESS).refresh_token, "here")
	assert_eq(sessions.find_session("http://127.0.0.1:3000").refresh_token, "there")
	assert_null(sessions.find_session("https://other.example.com"))


func test_saves_over_the_one_before() -> void:
	sessions.save_session(ADDRESS, _session_with("old"))
	sessions.save_session(ADDRESS, _session_with("new"))

	assert_eq(sessions.find_session(ADDRESS).refresh_token, "new")
	assert_eq(DirAccess.get_files_at(FOLDER).size(), 1)


## Nothing is there at first, as when the phone was full. Later that says that the player is gone.
func test_updates_the_one_of_the_same_player_only() -> void:
	var own := _session_with("first")
	sessions.update_session(ADDRESS, own)
	assert_eq(sessions.find_session(ADDRESS).refresh_token, "first")
	own.refresh_token = "second"
	sessions.update_session(ADDRESS, own)
	assert_eq(sessions.find_session(ADDRESS).refresh_token, "second")

	sessions.update_session(ADDRESS, _session_with("of somebody else"))
	assert_eq(sessions.find_session(ADDRESS).refresh_token, "second")

	sessions.forget_session(ADDRESS)
	sessions.update_session(ADDRESS, own)
	assert_false(sessions.has_session(ADDRESS))


func test_forgets() -> void:
	sessions.forget_session(ADDRESS)
	sessions.save_session(ADDRESS, _session_with("secret"))
	sessions.forget_session(ADDRESS)

	assert_null(sessions.find_session(ADDRESS))


func test_forgets_the_same_player_only() -> void:
	var stores: Array[SessionStore] = [sessions, SessionMemory.new()]
	for store: SessionStore in stores:
		var own := _session_with("first")
		store.save_session(ADDRESS, own)
		store.forget_player(ADDRESS, _session_with("first"))
		store.forget_player(ADDRESS, null)
		assert_true(store.has_session(ADDRESS))

		# A newer token of the same player changes nothing about who it is.
		own.refresh_token = "second"
		store.forget_player(ADDRESS, own)
		assert_false(store.has_session(ADDRESS))
		store.forget_player(ADDRESS, own)
		assert_false(store.has_session(ADDRESS))


func test_a_crash_while_saving_leaves_the_old_one() -> void:
	sessions.save_session(ADDRESS, _session_with("old"))
	var path := FOLDER.path_join(DirAccess.get_files_at(FOLDER)[0])
	var half := FileAccess.open(path + ".new", FileAccess.WRITE)
	half.store_string('{"guestSecret": "n')
	half.close()
	assert_eq(sessions.find_session(ADDRESS).refresh_token, "old")

	sessions.save_session(ADDRESS, _session_with("new"))
	assert_eq(sessions.find_session(ADDRESS).refresh_token, "new")


## A folder in its place stands in for a phone that can't write the new file.
func test_a_save_that_fails_leaves_the_old_one() -> void:
	sessions.save_session(ADDRESS, _session_with("old"))
	var path := FOLDER.path_join(DirAccess.get_files_at(FOLDER)[0])
	DirAccess.make_dir_absolute(path + ".new")
	sessions.save_session(ADDRESS, _session_with("new"))
	DirAccess.remove_absolute(path + ".new")

	assert_push_error("can't store the session")
	assert_eq(sessions.find_session(ADDRESS).refresh_token, "old")


func test_a_broken_file_is_not_the_same_as_none() -> void:
	assert_false(sessions.has_session(ADDRESS))
	sessions.save_session(ADDRESS, _session_with("secret"))
	var path := FOLDER.path_join(DirAccess.get_files_at(FOLDER)[0])
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string('{"guestSecret": 7')
	broken.close()

	assert_null(sessions.find_session(ADDRESS))
	assert_true(sessions.has_session(ADDRESS))
	sessions.forget_session(ADDRESS)
	assert_false(sessions.has_session(ADDRESS))


func test_forgets_a_broken_file_for_any_player() -> void:
	sessions.save_session(ADDRESS, _session_with("secret"))
	var path := FOLDER.path_join(DirAccess.get_files_at(FOLDER)[0])
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string('{"guestSecret": 7')
	broken.close()

	sessions.forget_player(ADDRESS, _session_with("of somebody else"))
	assert_false(sessions.has_session(ADDRESS))


func _session_with(refresh_token: String) -> Session:
	var session := Session.new()
	session.refresh_token = refresh_token
	return session
