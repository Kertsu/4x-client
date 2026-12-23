extends RefCounted
## Who gets in on the fake server, by the engine's rules for guests: every player on one phone at a
## time.

const Answer := preload("../connection/answer.gd")
const FakePlayer := preload("fake_player.gd")
const Uuid := preload("../shared/uuid.gd")

const FOUND := 200
const CREATED := 201

const MS_PER_SECOND := 1000
const ACCESS_MS := 900 * MS_PER_SECOND
const RETRY_MS := 30 * MS_PER_SECOND
const LONGEST_ABSENCE_MS := 60 * 24 * 3600 * MS_PER_SECOND

## Every session there was, because a token of an ended one is refused for its own reason.
var _sessions: Array[FakeSession] = []


class FakeSession:
	extends RefCounted
	var player: FakePlayer
	## Until when each access token works.
	var access_tokens: Dictionary[String, int] = {}
	var refresh_token := ""
	var refreshed_ms := 0
	## The refresh token that got the current one, and when it was first used. It may be sent again
	## for a while, in case the answer got lost.
	var retry_token := ""
	var used_ms := 0
	var spent_tokens: Array[String] = []
	## Empty while it goes on.
	var end_reason := ""


## `is_new` is whether the player is here for the first time.
func sign_in(player: FakePlayer, is_new: bool, now_ms: int) -> Answer:
	end(player, "signed-in-elsewhere")

	var session := FakeSession.new()
	session.player = player
	_sessions.append(session)
	return _give_tokens(session, CREATED if is_new else FOUND, now_ms)


func refresh(token: String, now_ms: int) -> Answer:
	var session := _find_by_refresh_token(token)
	if not session:
		return _refuse("INVALID_REFRESH_TOKEN")

	var is_current := token == session.refresh_token
	var is_retry := token == session.retry_token and now_ms < session.used_ms + RETRY_MS
	if not session.end_reason and not is_current and not is_retry:
		session.end_reason = "refresh-reuse"
	if session.end_reason:
		return _refuse_ended(session)
	if now_ms >= session.refreshed_ms + LONGEST_ABSENCE_MS:
		return _refuse("SESSION_EXPIRED")

	session.spent_tokens.append(session.refresh_token)
	if is_current:
		session.retry_token = token
		session.used_ms = now_ms
	return _give_tokens(session, FOUND, now_ms)


## Null for an access token that is good.
func find_refusal(access_token: String, now_ms: int) -> Answer:
	var session := _find_by_access_token(access_token)
	if not session:
		return _refuse("UNAUTHORIZED")
	if now_ms >= session.access_tokens[access_token]:
		return _refuse("ACCESS_TOKEN_EXPIRED")

	return _refuse_ended(session) if session.end_reason else null


## Whose access token it is.
func get_player(access_token: String) -> FakePlayer:
	return _find_by_access_token(access_token).player


## Ends the session of `player` that goes on, if there is one.
func end(player: FakePlayer, reason: String) -> void:
	for session: FakeSession in _sessions:
		if session.player == player and not session.end_reason:
			session.end_reason = reason


func _find_by_access_token(token: String) -> FakeSession:
	for session: FakeSession in _sessions:
		if token in session.access_tokens:
			return session

	return null


func _find_by_refresh_token(token: String) -> FakeSession:
	for session: FakeSession in _sessions:
		if token == session.refresh_token or token in session.spent_tokens:
			return session

	return null


func _give_tokens(session: FakeSession, status: int, now_ms: int) -> Answer:
	var access_token := Uuid.random()
	# The engine writes the end of a token down in whole seconds.
	session.access_tokens[access_token] = ((now_ms + ACCESS_MS) / MS_PER_SECOND * MS_PER_SECOND)
	session.refresh_token = Uuid.random()
	session.refreshed_ms = now_ms
	return Answer.of(
		status, JSON.stringify({"accessToken": access_token, "refreshToken": session.refresh_token})
	)


func _refuse_ended(session: FakeSession) -> Answer:
	return _refuse("SESSION_REVOKED", {"reason": session.end_reason})


func _refuse(code: String, details: Dictionary = {}) -> Answer:
	var refusal := {"error": code, "message": "refused by the fake server"}
	refusal.merge(details)
	return Answer.of(Answer.UNAUTHORIZED, JSON.stringify(refusal))
