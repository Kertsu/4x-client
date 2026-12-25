extends RefCounted
## Brings requests to the server and sends each one again until it is decided.
##
## One is on its way at a time. The next leaves when the answer before it is in, so every answer is
## newer than the one before it, and a late one can't bring old state back. An action goes before a
## read that still waits, and a read that an order waits for before one in the background. Only a
## read that has to know what was there before the next action leaves before that. An action that
## can't be written yet lets everything else go past it.
##
## A read that the server fails to answer lets the others go first, so it holds up nothing else. It
## is tried less and less, however well the others do.
##
## Once the server has refused the app because it is too old, nothing is sent any more but what it
## takes from any app. Everything else ends with that refusal, at once.
##
## A request whose token has run out waits here for the next token, and its sender doesn't notice.

signal connection_lost
signal connection_restored
## The server doesn't let the player in any more, for the reason in `refusal`. `access` is gone by
## now, and whoever listens drops what still waits.
signal access_lost(refusal: Answer)
## An answer named the pack that its server plays by, and `is_outdated` when it also said that it
## was replaced. It comes before whoever asked has the answer.
signal pack_named(pack_hash: String, is_outdated: bool)

## The server takes no app as old as this one. It comes once, when everything that waited for the
## server has ended with `refusal`.
signal update_required(refusal: Answer)

const Access := preload("access.gd")
const Answer := preload("answer.gd")
const Backoff := preload("../time/backoff.gd")
const Clock := preload("../time/clock.gd")
const Parcel := preload("parcel.gd")
const Request := preload("request.gd")

## How long something the player waits for is tried before it ends undecided.
const PATIENCE_SECONDS := 30.0

## New tokens a request is tried with. If the server refuses them all, the token isn't the reason.
const MOST_NEW_TOKENS := 2

const MS_PER_SECOND := 1000.0

## Lets the requests in. Null while nobody signs in.
var access: Access
## Goes along with every request.
var app: FourXApp
## What the server said when it refused the app for its age. Null until then. It is never null
## again, because the app gets no newer while it runs.
var update_refusal: Answer
## Whether the server with this pack was replaced, so `func(pack_hash: String) -> bool`. What it
## says to a read doesn't count any more. The read is sent again, as if that server had refused
## already, like every outdated one does within seconds.
var is_replaced: Callable
## Whether the last request was answered.
var is_online := true

var _connection: FourXConnection
var _clock: Clock
var _parcels: Array[Parcel] = []
var _is_working := false

var _backoff := Backoff.new(Parcel.LONGEST_RETRY_DELAY_SECONDS)
## Nothing is sent before this moment, in ticks.
var _wait_until_ms := 0
## Whether the server asked for that wait. Then nothing cuts it short.
var _is_told_to_wait := false
## Whether an action came up since the last request left. It doesn't wait if that one fails.
var _is_action_new := false
var _last_answer := Answer.none()
var _alarm: Clock.Alarm
var _is_update_untold := false


func _init(connection: FourXConnection, clock: Clock) -> void:
	_connection = connection
	_clock = clock


## Gives the server's decision. What isn't decided in time ends with the last thing the server said,
## or with `Answer.none()`, and may have run all the same.
func deliver(request: Request, patience_seconds: float = PATIENCE_SECONDS) -> Answer:
	if _is_app_too_old_for(request):
		return _refuse_for_update()

	var parcel := Parcel.new(request, patience_seconds, _clock)
	_parcels.append(parcel)
	if request.is_action():
		# How long a read has failed before is no reason for the player to wait.
		_backoff.reset()
		_is_action_new = true
	hurry()

	return await parcel.wait_until_decided()


## Tries again now, if it was waiting for the connection to come back. What the server fails to
## answer goes on waiting, except for `request`.
func hurry(request: Request = null) -> void:
	for parcel: Parcel in _parcels:
		if parcel.request == request:
			parcel.hurry()
	if not _is_told_to_wait:
		_wait_until_ms = 0
	if _alarm:
		_alarm.ring()
	if not _is_working:
		@warning_ignore("missing_await")
		_work()


## Whether nothing is on its way.
func is_idle() -> bool:
	return _parcels.is_empty()


## Ends everything that is still on its way, undecided, with `answer`.
func drop_everything(answer: Answer) -> void:
	var parcels := _parcels.duplicate()
	_parcels.clear()
	for parcel: Parcel in parcels:
		parcel.answer = answer
		parcel.decide()


## Forgets everything that is still on its way. Whoever waits for it hears nothing more. A token
## that comes late isn't taken any more, because somebody else can have signed in by then.
func forget_everything() -> void:
	access = null
	_parcels.clear()


func _work() -> void:
	_is_working = true
	while not _parcels.is_empty():
		var parcel := _next_parcel()
		if not parcel or _clock.ticks_ms() < _wait_until_ms:
			await _pause()
		elif access and not access.token:
			await _renew_access()
		else:
			await _send(parcel)
			if parcel.is_ahead_of_its_sender() and not _parcels.is_empty():
				# A server inside the game can answer at once. The sender gets that answer first.
				await _sleep(0.0)
		_return_overdue_parcels()
	_is_working = false


## Null while every one of them has to wait.
func _next_parcel() -> Parcel:
	var first: Parcel = null
	for parcel: Parcel in _parcels:
		if parcel.goes_first():
			first = parcel
	if first and first.failed_ms == Parcel.NEVER_FAILED:
		return first

	# Once it has failed, only the actions wait for it. How the other reads do says whether it is the
	# only one that fails.
	var next: Parcel = null
	for parcel: Parcel in _parcels:
		if parcel.request.is_action():
			if first or parcel.request.is_held_up():
				continue
			return parcel
		if parcel.wait_left_ms() == 0 and (not next or parcel.goes_before(next)):
			next = parcel

	return next


func _send(parcel: Parcel) -> void:
	var was_online := is_online
	parcel.request.token = access.token if access else ""
	parcel.request.write_body()
	var answer := await _exchange(parcel.request)

	# While it is still here, nobody has signed out, so `access` is the one it was sent with.
	if parcel in _parcels:
		if _is_for_its_token(answer, parcel):
			parcel.refused_tokens += 1
			_lose_access_for(access.drop_token(answer))
		else:
			if answer.is_final():
				parcel.answer = answer
				_parcels.erase(parcel)
				for other: Parcel in _parcels:
					other.note_other_answer()
				parcel.decide()
			else:
				parcel.fail(answer)

	_tell_connection(was_online)
	await _tell_update()


func _is_for_its_token(answer: Answer, parcel: Parcel) -> bool:
	return (
		answer.status == Answer.UNAUTHORIZED
		and access != null
		and parcel.refused_tokens < MOST_NEW_TOKENS
	)


func _renew_access() -> void:
	var was_online := is_online
	var asking := access
	var request := asking.request_token()
	var is_too_old := _is_app_too_old_for(request)
	var answer := _refuse_for_update() if is_too_old else await _exchange(request)

	# After signing out, a late token must not bring the player back.
	if asking == access and answer.is_for_old_app():
		# That says nothing about the player. But without a token nothing else gets through either.
		_end_for_update(_parcels)
	elif asking == access and answer.is_final():
		_lose_access_for(asking.take(answer))

	_tell_connection(was_online)
	await _tell_update()


## Does nothing without a refusal.
func _lose_access_for(refusal: Answer) -> void:
	if refusal:
		access = null
		access_lost.emit(refusal)


## Sends the request once, and plans when the next one may leave.
func _exchange(request: Request) -> Answer:
	_is_action_new = false
	request.app = app
	var sent_ticks_ms := _clock.ticks_ms()
	var answer: Answer = await _connection.send(request)
	if answer.pack_hash and answer.code() != Answer.SERVER_STARTING:
		pack_named.emit(answer.pack_hash, answer.code() == Answer.PACK_OUTDATED)
	if answer.is_for_old_app():
		_is_update_untold = update_refusal == null
		update_refusal = answer
	elif _is_from_replaced_server(answer, request):
		answer = Answer.outdated()
	answer.sent_ticks_ms = sent_ticks_ms
	answer.received_ticks_ms = _clock.ticks_ms()

	is_online = answer.status != Answer.NO_STATUS
	_last_answer = answer
	_plan_next_send(answer)
	return answer


## What an order did there is done, and the pack is asked for by whoever knows about both servers.
func _is_from_replaced_server(answer: Answer, request: Request) -> bool:
	if not answer.pack_hash or request.is_action() or request.is_about_pack:
		return false

	return is_replaced.is_valid() and is_replaced.call(answer.pack_hash)


func _is_app_too_old_for(request: Request) -> bool:
	return update_refusal != null and not request.is_for_any_app


## What the server would say again, as an answer of now.
func _refuse_for_update() -> Answer:
	var refusal := Answer.of(update_refusal.status, JSON.stringify(update_refusal.body))
	refusal.sent_ticks_ms = _clock.ticks_ms()
	refusal.received_ticks_ms = refusal.sent_ticks_ms
	return refusal


func _end_for_update(parcels: Array[Parcel]) -> void:
	for parcel: Parcel in parcels.duplicate():
		# Whoever got the result of the one before can have signed out.
		if parcel in _parcels:
			_parcels.erase(parcel)
			parcel.answer = _refuse_for_update()
			parcel.decide()


func _tell_update() -> void:
	if not _is_update_untold:
		return

	_is_update_untold = false
	_end_for_update(
		_parcels.filter(func(parcel: Parcel) -> bool: return not parcel.request.is_for_any_app)
	)
	# A server inside the game can answer at once. The sender gets that answer first.
	await _sleep(0.0)
	update_required.emit(update_refusal)


func _tell_connection(was_online: bool) -> void:
	if is_online and not was_online:
		connection_restored.emit()
	elif was_online and not is_online:
		connection_lost.emit()


func _plan_next_send(answer: Answer) -> void:
	_wait_until_ms = 0
	_is_told_to_wait = answer.retry_after_seconds > 0.0
	if answer.is_final():
		_backoff.reset()
		return
	if _is_action_new and not _is_told_to_wait and _has_action_in_time():
		return

	var seconds := answer.retry_after_seconds if _is_told_to_wait else _backoff.next_seconds()
	_wait_until_ms = _clock.ticks_ms() + int(seconds * MS_PER_SECOND)


func _has_action_in_time() -> bool:
	return _parcels.any(
		func(parcel: Parcel) -> bool:
			return parcel.request.is_action() and parcel.patience_left_seconds() > 0.0
	)


## Waits until it can send one of them again, or until the first runs out of patience.
func _pause() -> void:
	var wait_ms := _wait_until_ms - _clock.ticks_ms()
	var seconds := INF
	for parcel: Parcel in _parcels:
		seconds = minf(seconds, parcel.patience_left_seconds())
		# What lets an order go on is an answer to something else, and not the time.
		if not parcel.request.is_held_up():
			seconds = minf(seconds, maxi(wait_ms, parcel.wait_left_ms()) / MS_PER_SECOND)

	await _sleep(maxf(0.0, seconds))


func _sleep(seconds: float) -> void:
	_alarm = _clock.alarm_in(seconds)
	await _alarm.rang
	_alarm = null


func _return_overdue_parcels() -> void:
	for parcel: Parcel in _parcels.duplicate():
		# Whoever got the result of the one before can have freed the client.
		if parcel in _parcels and parcel.patience_left_seconds() <= 0.0:
			# What a busy server said holds for everything that waits for it, sent or not.
			if _is_told_to_wait:
				parcel.answer = _last_answer
			_parcels.erase(parcel)
			parcel.decide()
