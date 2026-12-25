extends RefCounted
## Keeps a line open on which the server tells at once what is new in the player's alliance.
##
## News make things faster and never right. So nothing here says what is true: a message only says
## what may be old, and everything is read as if somebody had asked. Whatever the line misses, the
## parts still find by asking as often as without it.
##
## A line ends all the time, and mostly nobody can say why it wasn't let in. So this never decides
## that a session is over. It asks the server something ordinary, and the courier deals with the
## answer like with any other: it gets a new token, or tells that the player was signed out.

## Something may have been missed: the base, the alliance and the inbox may be old.
signal missed
## The player is in another alliance than before, or in none.
signal alliance_changed
## Somebody has joined the player's alliance or left it.
signal members_changed
## Somebody has written to the player's alliance.
signal announced

signal _checked

const Answer := preload("../connection/answer.gd")
const Backoff := preload("../time/backoff.gd")
const Clock := preload("../time/clock.gd")
const Courier := preload("../connection/courier.gd")
const LiveLine := preload("../connection/live_line.gd")
const Request := preload("../connection/request.gd")
const Stopwatch := preload("../time/stopwatch.gd")

const PATH := "/live?baseId=%s"
## Something small that only a signed in player gets.
const ORDINARY_PATH := "/accounts/me"

const MS_PER_SECOND := 1000.0

## What the engine closes a line for. After any other reason, the next one is opened after a pause.
const MESSAGE_SENT := 1008
const MESSAGE_TOO_BIG := 1009
const REPLACED := 4000
const TOKEN_EXPIRED := 4001
const SESSION_ENDED := 4002

## A line without a hello after this time never came about.
const LONGEST_OPENING_SECONDS := 20.0
## A line that ends sooner after its hello doesn't count: the pause before the next one goes on
## growing.
const STANDS_AFTER_SECONDS := 30.0
## Up to this. A server without live updates is asked this seldom in the end.
const LONGEST_PAUSE_SECONDS := 600.0
## Of every pause, at least this share is waited, and the rest is up to chance. Else all players
## would come back in the same moment after a server was started again.
const SHORTEST_SHARE := 0.5

## How long to wait for a token that is on its way, before looking again.
const SECONDS_FOR_NEXT_TOKEN := 1.0

## News wait this long for others that come with them, so that all of them lead to one read.
const GATHERING_SECONDS := 0.3
## The least time from one time of telling to the next, when news don't stop coming.
const SECONDS_BETWEEN_NEWS := 1.0
## After `resync`, every client of all servers reads again. Each picks a moment of its own.
const LONGEST_RESYNC_SECONDS := 5.0

var _connection: FourXConnection
var _courier: Courier
var _clock: Clock

## The base to hear about. Empty while nobody is signed in.
var _base_id := ""
var _is_asleep := false
## Whether the server has closed a line for something that only a fault of the client explains.
var _is_faulty := false

## Null while there is none.
var _line: LiveLine
## Whether the connection gave a line when it was asked last. Without one, nothing is checked.
var _has_lines := false
## Whether the token may be the reason for the end of the last line.
var _is_token_doubtful := false
## The token that the last line was opened with.
var _token := ""
## Runs since the hello of the line. Null before that.
var _standing: Stopwatch
## Runs since the last line was opened, to notice a sleep.
var _awake: Stopwatch
var _backoff := Backoff.new(LONGEST_PAUSE_SECONDS)
## For the next line, or for the end of the patience with this one.
var _line_alarm: Clock.Alarm
## Another one after everything that makes a check pointless that is on its way.
var _attempt := 0

## Whether an ordinary request is on its way. Without a connection it can take long, and one is
## enough.
var _is_checking := false
## Whether the server gave an answer to the last one, and not only that it is busy.
var _is_check_decided := false

## The signals to emit when the time has come.
var _news: Array[Signal] = []
var _news_alarm: Clock.Alarm
var _resync_alarm: Clock.Alarm
var _earliest_news_ms := 0


func _init(connection: FourXConnection, courier: Courier, clock: Clock) -> void:
	_connection = connection
	_courier = courier
	_clock = clock


## Begins for the player who has just come into this base.
func start(base_id: String) -> void:
	_base_id = base_id
	_let_go()
	_backoff.reset()
	_is_token_doubtful = false
	if _may_open():
		@warning_ignore("missing_await")
		_open()


## Ends the line, because the player has left, or no line would be let in any more.
func stop() -> void:
	_base_id = ""
	_let_go()


## Ends the line while the app is in the background, where nobody would hear it.
func sleep() -> void:
	_is_asleep = true
	_let_go()


## Opens a new line, because the one from before the sleep is dead, whatever it says. The player is
## back, so this also comes after a line that another client of the same session has replaced.
func wake() -> void:
	_is_asleep = false
	_open_anew()


## The phone seems to have slept, or its clock was changed. Without a word from the app, this is all
## there is to see of a sleep.
func notice_sleep() -> void:
	if _awake and _awake.has_jumped():
		_open_anew()


func _may_open() -> bool:
	return _base_id != "" and not _is_asleep and not _is_faulty and not _courier.update_refusal


## After a sleep, the token has mostly run out. What the client reads at that moment gets another.
func _open_anew() -> void:
	_let_go()
	_backoff.reset()
	_is_token_doubtful = true
	if _may_open():
		_open_after_pause()


## Ends all that is under way.
func _let_go() -> void:
	_attempt += 1
	_drop_line()
	_awake = null
	_news.clear()
	for alarm: Clock.Alarm in [_news_alarm, _resync_alarm]:
		if alarm:
			alarm.cancel()
	_news_alarm = null
	_resync_alarm = null


func _drop_line() -> void:
	if _line_alarm:
		_line_alarm.cancel()
	_line_alarm = null
	_standing = null
	if not _line:
		return

	var line := _line
	_line = null
	line.told.disconnect(_on_told)
	line.ended.disconnect(_on_ended)
	line.close()


func _open() -> void:
	_line_alarm = null
	if not _courier.access.token and not _courier.is_idle():
		# Somebody else's request is getting the next token, so another one would only be in its way.
		_line_alarm = _clock.alarm_in(SECONDS_FOR_NEXT_TOKEN)
		_line_alarm.rang.connect(_open)
		return

	var is_doubtful := _is_token_doubtful or not _courier.access.token
	if is_doubtful and not await _is_still_wanted_after_check():
		return
	if _is_token_doubtful:
		_open_after_pause()
		return

	_awake = Stopwatch.new(_clock)
	_token = _courier.access.token
	var request := Request.read(PATH % _base_id)
	request.token = _token
	request.app = _courier.app
	_line = _connection.listen(request)
	_has_lines = _line != null
	if not _has_lines:
		return

	_line.told.connect(_on_told)
	_line.ended.connect(_on_ended)
	_line_alarm = _clock.alarm_in(LONGEST_OPENING_SECONDS)
	_line_alarm.rang.connect(_on_ended.bind(LiveLine.NO_CODE))


func _on_told(message: Dictionary) -> void:
	# What is new here is what a later engine tells, and asking finds that too.
	match message.get("type"):
		"hello":
			_line_alarm.cancel()
			_standing = Stopwatch.new(_clock)
			if _resync_alarm:
				_resync_alarm.cancel()
			_resync_alarm = null
			# Also after the first one, although the base has just been read: what happened between that
			# read and this moment is in neither of them.
			_tell_soon(missed)
		"resync":
			if not _resync_alarm:
				_resync_alarm = _clock.alarm_in(randf_range(0.0, LONGEST_RESYNC_SECONDS))
				_resync_alarm.rang.connect(_on_resync)
		"alliance":
			_tell_soon(alliance_changed)
		"member.joined", "member.left":
			_tell_soon(members_changed)
		"announcement.posted":
			_tell_soon(announced)


func _on_resync() -> void:
	_resync_alarm = null
	_tell_soon(missed)


func _on_ended(code: int) -> void:
	var was_let_in := _standing != null
	if was_let_in and _standing.seconds() >= STANDS_AFTER_SECONDS:
		_backoff.reset()
	_drop_line()
	if code == REPLACED:
		# Opening another one would throw that one out, and so on.
		return
	if code in [MESSAGE_SENT, MESSAGE_TOO_BIG]:
		_is_faulty = true
		push_warning("4x-client gets no live updates: the server closed the line with %d." % code)
		return

	_is_token_doubtful = not was_let_in or code == TOKEN_EXPIRED
	# At once, because the player can't go on here. After every other end, somebody else can have
	# found out about the token before the pause is over.
	if code != SESSION_ENDED or await _is_still_wanted_after_check():
		_open_after_pause()


## Has the courier find out what is wrong with the token, unless it has another one by now. Without
## a connection this waits for it. A server that is busy for long isn't asked on and on: then the
## token stays doubtful. False when no line is wanted any more after that, such as when the session
## has ended or the app turned out to be too old.
func _is_still_wanted_after_check() -> bool:
	var attempt := _attempt
	if _is_checking:
		await _checked
	elif _has_lines and _courier.access.token in ["", _token]:
		_is_checking = true
		var answer := await _courier.deliver(Request.read(ORDINARY_PATH))
		while answer.status == Answer.NO_STATUS and _base_id:
			answer = await _courier.deliver(Request.read(ORDINARY_PATH))
		_is_checking = false
		_is_check_decided = answer.is_final()
		_checked.emit()
	else:
		_is_check_decided = true
	if attempt != _attempt or not _may_open():
		return false

	_is_token_doubtful = not _is_check_decided
	return true


func _open_after_pause() -> void:
	var seconds := _backoff.next_seconds() * randf_range(SHORTEST_SHARE, 1.0)
	_line_alarm = _clock.alarm_in(seconds)
	_line_alarm.rang.connect(_open)


func _tell_soon(news: Signal) -> void:
	if news not in _news:
		_news.append(news)
	if _news_alarm:
		return

	var wait_seconds := (_earliest_news_ms - _clock.ticks_ms()) / MS_PER_SECOND
	_news_alarm = _clock.alarm_in(maxf(GATHERING_SECONDS, wait_seconds))
	_news_alarm.rang.connect(_tell)


func _tell() -> void:
	_news_alarm = null
	_earliest_news_ms = _clock.ticks_ms() + int(SECONDS_BETWEEN_NEWS * MS_PER_SECOND)
	var news := _news
	_news = []
	var attempt := _attempt
	for each: Signal in news:
		# Whoever hears of what is read now can have signed the player out.
		if attempt == _attempt:
			each.emit()
