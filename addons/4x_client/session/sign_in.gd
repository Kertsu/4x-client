extends RefCounted
## Brings the player into their base: with the stored session, or else with a new account and a new
## base.
##
## This is the only place that knows the engine's developer sign-in. Whatever takes its place can
## change here, and a game goes on calling `FourXClient.sign_in`.

const Answer := preload("../connection/answer.gd")
const Courier := preload("../connection/courier.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Request := preload("../connection/request.gd")
const Session := preload("session.gd")
const SessionStore := preload("session_store.gd")

## The engine wants a name for an account and shows it to nobody.
const ACCOUNT_NAME := "player"

const BASE_LIMIT_REACHED := "BASE_LIMIT_REACHED"

## The answer with the player's base in it, once `run` has succeeded.
var base: Answer

var _courier: Courier
var _sessions: SessionStore
var _address: String


func _init(courier: Courier, sessions: SessionStore, address: String) -> void:
	_courier = courier
	_sessions = sessions
	_address = address


## A stored session that can't be read, or that the server doesn't know any more, is refused and not
## replaced by a new base without asking.
func run() -> FourXResult:
	var session := _sessions.find_session(_address)
	if not session and _sessions.has_session(_address):
		return FourXResult.refusal(FourXResult.SESSION_UNREADABLE)
	if not session:
		var answer := await _courier.deliver(Request.action("/accounts", {"name": ACCOUNT_NAME}))
		var problem := _problem_with(answer, "token")
		if problem:
			return problem
		session = Session.new(str(answer.body.token))
		_sessions.save_session(_address, session)

	_courier.token = session.token
	return await _enter_base(session)


func _enter_base(session: Session) -> FourXResult:
	var request := (
		Request.read("/bases/%s" % session.base_id)
		if session.base_id
		else Request.action("/bases", null, session.founding_key)
	)
	base = await _courier.deliver(request)
	if base.code() == BASE_LIMIT_REACHED:
		return await _enter_forgotten_base(session)
	var problem := _problem_with(base, "id")
	if problem:
		return problem

	if not session.base_id:
		session.base_id = str(base.body.id)
		_sessions.save_session(_address, session)

	return FourXResult.success()


## The base was founded, but the player never heard of it, and by now the engine has forgotten the
## founding key.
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

	_sessions.save_session(_address, session)
	return await _enter_base(session)


## Null for an answer that has what was asked for, with a text in `needed_field`.
func _problem_with(answer: Answer, needed_field: String) -> FourXResult:
	if not answer.is_ok():
		return FourXResult.refusal(answer.code(), answer.message())

	var problems: Array[String] = []
	JsonRecord.of(answer.body, "", problems).text(needed_field)
	if not problems.is_empty():
		return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0])

	return null
