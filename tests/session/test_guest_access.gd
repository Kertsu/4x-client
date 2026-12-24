extends GutTest

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const GuestAccess := preload("res://addons/4x_client/session/guest_access.gd")
const Session := preload("res://addons/4x_client/session/session.gd")
const SessionMemory := preload("res://addons/4x_client/session/session_memory.gd")

const ADDRESS := "https://play.example.com"

var sessions: SessionMemory
var session: Session
var access: GuestAccess


func before_each() -> void:
	sessions = SessionMemory.new()
	session = Session.new()
	access = GuestAccess.new(session, sessions, ADDRESS)


func test_signs_in_with_the_secret_of_the_phone() -> void:
	var request := access.request_token()

	assert_eq(request.method, "POST")
	assert_eq(request.path, "/auth/sign-in")
	assert_eq(_body_of(request), {"provider": "guest", "credential": session.guest_secret})
	assert_eq(request.key, "")


func test_gets_the_next_token_with_the_refresh_token() -> void:
	assert_null(access.take(_tokens(1)))
	assert_eq(access.token, "access-1")

	assert_null(access.drop_token(_refusal("ACCESS_TOKEN_EXPIRED")))
	assert_eq(access.token, "")
	var request := access.request_token()
	assert_eq(request.path, "/auth/refresh")
	assert_eq(_body_of(request), {"refreshToken": "refresh-1"})
	assert_eq(request.key, "")

	assert_null(access.take(_tokens(2)))
	assert_eq(access.token, "access-2")


## Else a game that is closed right now would come back with a token that works no more.
func test_stores_a_refresh_token_as_soon_as_it_has_it() -> void:
	access.take(_tokens(1))
	assert_eq(sessions.find_session(ADDRESS).refresh_token, "refresh-1")
	access.take(_tokens(2))
	assert_eq(sessions.find_session(ADDRESS).refresh_token, "refresh-2")


## The engine wants that, because it may have got a new secret to sign tokens with.
func test_refreshes_a_token_the_server_does_not_know() -> void:
	access.take(_tokens(1))
	assert_null(access.drop_token(_refusal("UNAUTHORIZED")))
	assert_eq(access.request_token().path, "/auth/refresh")


func test_signs_in_again_when_it_can_not_refresh() -> void:
	for refusal: Answer in [
		_refusal("INVALID_REFRESH_TOKEN"), _refusal("SESSION_EXPIRED"), _revoked("refresh-reuse")
	]:
		access.take(_tokens(1))
		access.drop_token(_refusal("ACCESS_TOKEN_EXPIRED"))
		assert_null(access.take(refusal))
		assert_eq(access.token, "")
		assert_eq(access.request_token().path, "/auth/sign-in", refusal.code())
		assert_eq(sessions.find_session(ADDRESS).refresh_token, "")


## Signing in tells for how long and why.
func test_signs_in_once_more_after_a_ban() -> void:
	access.take(_tokens(1))
	assert_null(access.drop_token(_revoked("ban")))
	assert_eq(access.request_token().path, "/auth/sign-in")

	var banned := _refusal("ACCOUNT_BANNED", 403)
	assert_eq(access.take(banned), banned)


func test_leaves_it_to_the_player_when_they_play_elsewhere() -> void:
	for reason: String in [
		"signed-in-elsewhere", "session-cap", "sign-out-everywhere", "deletion", "new"
	]:
		access.take(_tokens(1))
		var refusal := _revoked(reason)
		assert_eq(access.drop_token(refusal), refusal, reason)
		assert_eq(sessions.find_session(ADDRESS).refresh_token, "")

		access.take(_tokens(1))
		access.drop_token(_refusal("ACCESS_TOKEN_EXPIRED"))
		assert_eq(access.take(refusal), refusal, reason)


func test_comes_back_from_elsewhere_when_the_game_opens() -> void:
	session.refresh_token = "refresh-1"
	assert_null(access.take(_revoked("signed-in-elsewhere")))
	assert_eq(access.request_token().path, "/auth/sign-in")


## Whatever it says. Else it would sign in again and again.
func test_ends_with_a_refused_sign_in() -> void:
	for refusal: Answer in [
		_refusal("INVALID_CREDENTIAL"),
		_refusal("ACCOUNT_BANNED", 403),
		_refusal("SESSION_EXPIRED"),
		_revoked("ban"),
	]:
		assert_eq(access.take(refusal), refusal)


func test_ends_with_an_answer_it_can_not_read() -> void:
	for body: Dictionary in [
		{},
		{"accessToken": "a"},
		{"accessToken": 1, "refreshToken": "r"},
		{"accessToken": "", "refreshToken": "r"},
		{"accessToken": "a", "refreshToken": ""},
	]:
		var refusal := access.take(Answer.of(200, JSON.stringify(body)))
		assert_eq(refusal.code(), FourXResult.ANSWER_UNREADABLE)
		assert_ne(refusal.message(), "")
		assert_eq(access.token, "")


func test_remembers_the_account_the_secret_led_to() -> void:
	assert_null(access.take(_tokens(1, "account-1")))
	assert_eq(sessions.find_session(ADDRESS).account_id, "account-1")

	# A refresh doesn't say it.
	assert_null(access.take(_tokens(2)))
	assert_eq(sessions.find_session(ADDRESS).account_id, "account-1")


## Nothing of the new account is kept, so it says the same the next time.
func test_does_not_go_on_with_another_account() -> void:
	access.take(_tokens(1, "account-1"))
	access.drop_token(_refusal("UNAUTHORIZED"))
	access.take(_refusal("INVALID_REFRESH_TOKEN"))

	for number: int in 2:
		assert_eq(access.request_token().path, "/auth/sign-in")
		var refusal := access.take(_tokens(2, "account-2"))
		assert_eq(refusal.code(), FourXResult.ACCOUNT_DELETED)
		assert_eq(access.token, "")
		assert_eq(sessions.find_session(ADDRESS).account_id, "account-1")
		assert_eq(sessions.find_session(ADDRESS).refresh_token, "")


func _body_of(request: GuestAccess.Request) -> Dictionary:
	return request.body


func _tokens(number: int, account_id: String = "") -> Answer:
	var tokens := {"accessToken": "access-%d" % number, "refreshToken": "refresh-%d" % number}
	if account_id:
		tokens["accountId"] = account_id
	return Answer.of(200, JSON.stringify(tokens))


func _refusal(code: String, status: int = 401) -> Answer:
	return Answer.of(status, JSON.stringify({"error": code}))


func _revoked(reason: String) -> Answer:
	return Answer.of(401, JSON.stringify({"error": "SESSION_REVOKED", "reason": reason}))
