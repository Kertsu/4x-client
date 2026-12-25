extends RefCounted
## The lines on which the fake server tells news by itself, by the engine's rules.
##
## The engine puts more into its messages: what is new, and how far everything has come. A client
## that reads again after each of them needs none of that, so it isn't here.

const Clock := preload("../time/clock.gd")
const FakeAlliances := preload("fake_alliances.gd")
const FakeSessions := preload("fake_sessions.gd")
const LiveLine := preload("../connection/live_line.gd")
const Request := preload("../connection/request.gd")

const PATH := "/live?baseId="

## How many lines one session may hold. One more ends the oldest.
const MOST_PER_SESSION := 2

## Why the engine ends a line.
const REPLACED := 4000
const TOKEN_EXPIRED := 4001
const SESSION_ENDED := 4002

const MS_PER_SECOND := 1000.0

var _clock: Clock
var _alliances: FakeAlliances
var _sessions: FakeSessions
## The time on the server: `func() -> int`.
var _now_ms: Callable
## Whether the server doesn't let a line in: `func(request: Request) -> bool`.
var _refuses: Callable
## Those that were let in, oldest first.
var _lines: Array[FakeLine] = []


class FakeLine:
	extends LiveLine
	var request: Request
	var base_id: String
	var session: FakeSessions.FakeSession
	var is_closed := false
	## For what happens to it next: it is let in, its token runs out, or it ends.
	var next: Clock.Alarm

	func close() -> void:
		is_closed = true
		next = null

	func end(code: int) -> void:
		if not is_closed:
			ended.emit(code)


func _init(
	clock: Clock,
	alliances: FakeAlliances,
	sessions: FakeSessions,
	now_ms: Callable,
	refuses: Callable
) -> void:
	_clock = clock
	_alliances = alliances
	_sessions = sessions
	_now_ms = now_ms
	_refuses = refuses
	alliances.told.connect(_tell)


## The base that a line is about. Capital letters make no difference.
static func base_id_in(request: Request) -> String:
	return request.path.trim_prefix(PATH).to_lower()


## How many are open.
func count() -> int:
	_forget_closed()
	return _lines.size()


func open(request: Request, delay_seconds: float) -> LiveLine:
	var line := FakeLine.new()
	line.request = request
	line.base_id = base_id_in(request)
	line.next = _clock.alarm_in(delay_seconds)
	line.next.rang.connect(_let_in.bind(line))
	return line


## Ends the lines whose session has ended or whose token has run out by now.
func settle() -> void:
	_forget_closed()
	var now_ms: int = _now_ms.call()
	for line: FakeLine in _lines.duplicate():
		if line.session.end_reason or line.session.is_gone:
			_end(line, SESSION_ENDED)
		elif now_ms >= line.session.access_tokens[line.request.token]:
			_end(line, TOKEN_EXPIRED)


## The connection to everybody breaks.
func drop_all() -> void:
	_forget_closed()
	for line: FakeLine in _lines.duplicate():
		_end(line, LiveLine.NO_CODE)


func _let_in(line: FakeLine) -> void:
	if _refuses.call(line.request):
		line.end(LiveLine.NO_CODE)
		return

	line.session = _sessions.get_session(line.request.token)
	var now_ms: int = _now_ms.call()
	var lasts_ms := line.session.access_tokens[line.request.token] - now_ms
	line.next = _clock.alarm_in(lasts_ms / MS_PER_SECOND)
	line.next.rang.connect(_end.bind(line, TOKEN_EXPIRED))
	_forget_closed()
	_lines.append(line)
	var of_session := _lines.filter(
		func(other: FakeLine) -> bool: return other.session == line.session
	)
	if of_session.size() > MOST_PER_SESSION:
		var oldest: FakeLine = of_session[0]
		_end(oldest, REPLACED)

	var alliance := _alliances.find_of(line.base_id)
	var hello := {"type": "hello", "base": {"id": line.base_id}, "alliance": null}
	if alliance:
		hello["alliance"] = {"id": alliance.id}
	line.told.emit(hello)


## A moment later, because the server can be in the middle of an answer.
func _end(line: FakeLine, code: int) -> void:
	_lines.erase(line)
	line.next = _clock.alarm_in(0.0)
	line.next.rang.connect(line.end.bind(code))


func _tell(base_ids: Array, message: Dictionary) -> void:
	for line: FakeLine in _lines.duplicate():
		if line.base_id in base_ids and not line.is_closed:
			line.told.emit(message)


func _forget_closed() -> void:
	_lines = _lines.filter(func(line: FakeLine) -> bool: return not line.is_closed)
