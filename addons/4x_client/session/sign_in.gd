extends RefCounted
## Brings the player into their base: the one of the stored session, or else a new one. It also
## forgets them again.

const Answer := preload("../connection/answer.gd")
const Courier := preload("../connection/courier.gd")
const GuestAccess := preload("guest_access.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Request := preload("../connection/request.gd")
const Session := preload("session.gd")
const SessionStore := preload("session_store.gd")

## Refusals of a founding that a player who has a base can get. The engine looks for room on the map
## first, so on a full one it doesn't come to the base that is there.
const REFUSED_WITH_A_BASE := ["BASE_LIMIT_REACHED", "MAP_FULL"]

## The answer with the player's base in it, once `run` has succeeded.
var base: Answer

var _courier: Courier
var _sessions: SessionStore
var _address: String
## Whose session this client may forget: who was stored when it was made, and then whoever it tried
## to sign in last. Null when there was none, or none that can be read.
var _session: Session


func _init(courier: Courier, sessions: SessionStore, address: String) -> void:
	_courier = courier
	_sessions = sessions
	_address = address
	_session = sessions.find_session(address)


## A stored session that can't be read, or that the server doesn't know any more, is refused and not
## replaced by a new base without asking.
func run() -> FourXResult:
	_session = _sessions.find_session(_address)
	if not _session and _sessions.has_session(_address):
		return FourXResult.refusal(FourXResult.SESSION_UNREADABLE)
	if not _session:
		# Stored before the server hears of it, so that a game closed halfway finds the player again.
		_session = Session.new()
		_sessions.save_session(_address, _session)
	_session.was_stored = _sessions.has_session(_address)

	_courier.access = GuestAccess.new(_session, _sessions, _address)
	return await _enter_base(_session)


## Takes the player off this phone. Whoever another client has signed in since then stays.
func forget_player() -> void:
	_sessions.forget_player(_address, _session)


func _enter_base(session: Session) -> FourXResult:
	var request := (
		Request.read("/bases/%s" % session.base_id)
		if session.base_id
		else Request.action("/bases", null, session.founding_key)
	)
	base = await _courier.deliver(request)
	if base.code() in REFUSED_WITH_A_BASE:
		return await _enter_forgotten_base(session)
	if not base.is_ok():
		return FourXResult.refusal(base.code(), base.message())

	var problems: Array[String] = []
	var base_id := JsonRecord.of(base.body, "", problems).text("id")
	if not problems.is_empty():
		return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0])

	if not session.base_id:
		session.base_id = base_id
		_sessions.update_session(_address, session)

	return FourXResult.success()


## The base may have been founded without the player hearing of it, and by now the engine has
## forgotten the founding key.
func _enter_forgotten_base(session: Session) -> FourXResult:
	var answer := await _courier.deliver(Request.read("/accounts/me/bases"))
	if not answer.is_ok():
		return FourXResult.refusal(answer.code(), answer.message())

	var problems: Array[String] = []
	var bases := JsonRecord.of(answer.body, "", problems).records("bases")
	if not bases.is_empty():
		session.base_id = bases[0].text("baseId")
	if not problems.is_empty():
		return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0])
	if not session.base_id:
		return FourXResult.refusal(base.code(), base.message())

	_sessions.update_session(_address, session)
	return await _enter_base(session)
