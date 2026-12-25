extends FourXConnection
## The line between a client and a server, for a test to listen in on and to disturb.

const Clock := preload("res://addons/4x_client/time/clock.gd")
const LiveRelay := preload("live_relay.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

## Every request that was sent, oldest first. One that was sent again is here again.
var sent: Array[Request] = []
## While true, nothing gets to the server.
var is_cut := false
## How many of the next answers get lost on the way back. The server has done its work by then.
var lost_answers := 0
## How long answers are on their way back. The server gave them before that.
var seconds_back := 0.0
## Whatever ends like this, the server fails to answer, and only that. Empty for nothing.
var failing_path := ""
## The same, but nothing comes back at all.
var silent_path := ""
## The same, but the answer is that the server is busy.
var busy_path := ""
## Called before each request gets to the server, to change something there:
## `func(request: Request) -> void`.
var before_sending: Callable
## Whether the server may tell the client that something has changed.
var has_doorbell := false
## Whether the client can open lines on which the server tells what is new.
var has_live_updates := false
## Whether these get to no server, so that the test says itself what comes on them.
var is_live_by_hand := false
## What each of these lines was asked for with, oldest first.
var listened: Array[Request] = []
## The last of them.
var live: LiveRelay

var _server: FourXConnection
var _clock: Clock
var _unanswered := 0


func _init(server: FourXConnection, clock: Clock) -> void:
	_server = server
	_clock = clock
	server.doorbell_rang.connect(_on_doorbell_rang)


## Puts another server behind the line, such as one that has lost its database.
func switch_to(server: FourXConnection) -> void:
	_server = server


func address() -> String:
	return "line"


func send(request: Request) -> Answer:
	sent.append(request)
	if is_cut:
		return Answer.none()
	if silent_path and request.path.ends_with(silent_path):
		return Answer.none()
	if busy_path and request.path.ends_with(busy_path):
		return Answer.of(Answer.BUSY, "{}", "2")
	if failing_path and request.path.ends_with(failing_path):
		return Answer.of(Answer.FIRST_SERVER_ERROR, "")

	if before_sending.is_valid():
		before_sending.call(request)
	_unanswered += 1
	var answer: Answer = await _server.send(request)
	if seconds_back > 0.0:
		var arrival := _clock.alarm_in(seconds_back)
		await arrival.rang
	_unanswered -= 1
	if lost_answers > 0:
		lost_answers -= 1
		return Answer.none()
	return answer


## Whether the server still has something to answer.
func is_waiting() -> bool:
	return _unanswered > 0


func sent_to(path_end: String) -> Array[Request]:
	return sent.filter(func(request: Request) -> bool: return request.path.ends_with(path_end))


func reads() -> int:
	return (
		sent
		. filter(func(request: Request) -> bool: return request.method == RequestScript.GET)
		. size()
	)


func _on_doorbell_rang() -> void:
	if has_doorbell:
		doorbell_rang.emit()


func listen(request: Request) -> LiveLine:
	if not has_live_updates:
		return null

	listened.append(request)
	live = LiveRelay.new()
	if is_cut:
		live.end_soon(LiveLine.NO_CODE, _clock)
	elif not is_live_by_hand:
		live.follow(_server.listen(request), _is_dead)
	return live


func _is_dead() -> bool:
	return is_cut


## The kinds of messages that have come on the last of these lines, oldest first.
func heard() -> Array[String]:
	return live.heard if live else ([] as Array[String])


## Whether the last of these lines is still wanted by the client and by the server.
func is_listening() -> bool:
	return live != null and not live.is_over
