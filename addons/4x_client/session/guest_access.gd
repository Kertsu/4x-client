extends "../connection/access.gd"
## Lets a guest in: a player whom the server knows by a secret of their phone.
##
## The secret starts a session on the server. That gives a token that works for some minutes, and a
## refresh token that gets the next pair, once. This is the only script that knows the engine's
## sign-in. Another way to sign in can take its place, and a game goes on calling
## `FourXClient.sign_in`.

const JsonRecord := preload("../shared/json_record.gd")
const Session := preload("session.gd")
const SessionStore := preload("session_store.gd")

const INVALID_REFRESH_TOKEN := "INVALID_REFRESH_TOKEN"
const SESSION_EXPIRED := "SESSION_EXPIRED"
const SESSION_REVOKED := "SESSION_REVOKED"

## Ends of a session that the secret undoes without asking the player: a refresh whose answer got
## lost for too long, and a ban, for which signing in tells more. For any other end, such as playing
## on another phone, that would take the player away from what they chose.
const UNDONE_BY_ITSELF := ["refresh-reuse", "ban"]

var _session: Session
var _sessions: SessionStore
var _address: String
var _has_been_in := false


func _init(session: Session, sessions: SessionStore, address: String) -> void:
	_session = session
	_sessions = sessions
	_address = address


## Neither takes a key. Sent again, both lead to the same player.
func request_token() -> Request:
	if _session.refresh_token:
		var refresh := Request.action("/auth/refresh", {"refreshToken": _session.refresh_token}, "")
		refresh.is_for_any_app = true
		return refresh

	var guest := {"provider": "guest", "credential": _session.guest_secret}
	return Request.action("/auth/sign-in", guest, "")


func take(answer: Answer) -> Answer:
	if answer.is_ok():
		return _take_tokens(answer)

	var was_refresh := not _session.refresh_token.is_empty()
	_forget_refresh_token()
	return null if was_refresh and _may_sign_in_after(answer) else answer


func drop_token(refusal: Answer) -> Answer:
	token = ""
	if refusal.code() != SESSION_REVOKED:
		return null

	_forget_refresh_token()
	return null if _may_sign_in_after(refusal) else refusal


func _take_tokens(answer: Answer) -> Answer:
	var problems: Array[String] = []
	var tokens := JsonRecord.of(answer.body, "", problems)
	var access_token := tokens.text("accessToken")
	var refresh_token := tokens.text("refreshToken")
	if not access_token or not refresh_token:
		problems.append("a token is empty")
		return Answer.unreadable(problems[0])

	# Only the answer to the secret has it. Once an account is deleted, its secret starts a new one,
	# also when the answer that said so got lost.
	var account_id := tokens.text("accountId", "")
	if account_id and _session.account_id and account_id != _session.account_id:
		return Answer.refusal(FourXResult.ACCOUNT_DELETED)
	if account_id:
		_session.account_id = account_id

	# Saved before anything else, because the one before it works no more.
	_session.refresh_token = refresh_token
	_sessions.update_session(_address, _session)

	token = access_token
	_has_been_in = true
	return null


func _forget_refresh_token() -> void:
	_session.refresh_token = ""
	_sessions.update_session(_address, _session)


## Whether the secret may start a new session by itself, now that `refusal` ended the one before.
func _may_sign_in_after(refusal: Answer) -> bool:
	if refusal.code() == SESSION_REVOKED:
		# Someone who only just opened the game has chosen to play here.
		return not _has_been_in or refusal.body.get("reason") in UNDONE_BY_ITSELF

	return refusal.code() in [INVALID_REFRESH_TOKEN, SESSION_EXPIRED]
