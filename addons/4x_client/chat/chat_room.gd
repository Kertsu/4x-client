extends RefCounted
## One kind of chat: what the client knows of the player's channel there, reading it and posting.
##
## What is new is read again and again while somebody asks, and older messages only when a game
## wants them. `chat_log.gd` makes one list of all.

## There is something to show that no read has told.
signal changed

const Answer := preload("../connection/answer.gd")
const ChatLog := preload("chat_log.gd")
const ChatPage := preload("chat_page.gd")
const ChatSettings := preload("../pack/chat_settings.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Pack := preload("../pack/pack.gd")
const PartKeeper := preload("../part/part_keeper.gd")

const PATH := "chat/%s/messages"
const WHOLE_PATH := "/bases/%s/" + PATH

## The server's time that the client knows is late by less than this, but for right after a sleep.
const MOST_MS_BEHIND := 2_000

var _keeper: PartKeeper
var _pack: Pack
var _kind: String

## What is new. Null until somebody asks for it, so that a chat that nobody looks at reads nothing.
var _newest: KeptAnswer
## A new one for every channel, so that a late answer about the last one finds its own.
var _log := ChatLog.new()
## The older page that is being read, or null.
var _older: OlderRead


## A read that everybody waits for who wants older ones in the meantime.
class OlderRead:
	extends RefCounted
	signal finished(result: FourXResult)


func _init(keeper: PartKeeper, pack: Pack, kind: String) -> void:
	_keeper = keeper
	_pack = pack
	_kind = kind
	keeper.stopped.connect(forget)
	pack.replaced.connect(_follow_pack)


## Null for a chat that is closed.
func settings() -> ChatSettings:
	return _pack.chat.find(_kind)


## What is known now. It is read when that may be old.
func ask() -> ChatLog:
	if _open():
		_newest.ask()
	return _log


## Posts, and gives the result when the message is in the list, or half a minute later when the
## connection fails right then.
func post(text: String) -> FourXResult:
	var answer := await _keeper.send(PATH % _kind, {"text": text})
	if answer.is_ok():
		var problems: Array[String] = []
		var content := JsonRecord.of(answer.body, "", problems)
		var message := FourXChatMessage.of(content, _own_id())
		var channel_id := ChatPage.channel_in(content)
		if not problems.is_empty():
			if _newest:
				_newest.outdate()
			return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0])
		await _take_own(message, channel_id)
		return FourXResult.success()

	if ChatPage.refused(answer.code(), 0):
		_lose_channel(answer.code())
	elif answer.code() == "CHAT_RATE_LIMITED" and _open():
		# The last message can be from before a restart, or from another phone.
		await _keeper.renew(_newest)
	elif _newest:
		_newest.outdate()
	return FourXResult.refusal(answer.code(), answer.message())


## Reads the page before the first that is known, or the newest one. While it does, a second call
## waits for the same page.
func read_older() -> FourXResult:
	if not _keeper.find_base():
		return FourXResult.refusal(FourXResult.NOT_SIGNED_IN)
	if not _open():
		return FourXResult.refusal(ChatPage.NOT_ENABLED)
	if _older:
		return await _older.finished

	var read := OlderRead.new()
	_older = read
	var result := await _read_older()
	if _older == read:
		_older = null
	read.finished.emit(result)
	return result


## The server has just said that the player is in this alliance, or in none for an empty id. What is
## known of another one's chat is gone.
func follow_alliance(alliance_id: String) -> void:
	# While nothing is known, a read can be on its way, and that is about the right one.
	var is_known := _log.channel_id != "" or _log.refusal == ChatPage.NOT_IN_ALLIANCE
	if is_known and _log.channel_id != alliance_id:
		_begin_channel("")
		_aim()
		# A read that still waits does for this, so it isn't given up.
		outdate()


## Says that the player may be in another alliance by now, or in one at last. While somebody asks,
## the next read finds that out.
func outdate() -> void:
	if _newest:
		_newest.outdate()


## Forgets everything, because the player is gone or the chat is closed.
func forget() -> void:
	if _newest:
		_keeper.let_go(_newest)
	_newest = null
	_log = ChatLog.new()
	_older = null


## Begins to keep what is new. False for a chat that the player has none of.
func _open() -> bool:
	if not settings() or not _keeper.find_base():
		return false
	if _newest:
		return true

	_newest = _keeper.keep(PATH % _kind, _to_page)
	_newest.to_refused_state = ChatPage.refused
	_newest.taken.connect(_take_newest)
	return true


func _to_page(answer: JsonRecord, at_ms: int) -> ChatPage:
	return ChatPage.of(answer, at_ms, _own_id())


func _own_id() -> String:
	var base := _keeper.find_base()
	return base.id if base else ""


func _take_newest(page: ChatPage) -> void:
	if page.refusal:
		_begin_channel("")
		_log.refusal = page.refusal
	else:
		_enter_channel(page.channel_id)
		# What came after a message of the list before says nothing about the newest ones.
		var is_newest := _newest.reader.answered_path == _path()
		var is_of_no_use := _log.query() == "" and not is_newest
		if is_of_no_use or _log.take_newer(page, settings().keep):
			_newest.read_again()
	_aim()


## Shows the player's own message at once, or reads what others wrote before it.
func _take_own(message: FourXChatMessage, channel_id: String) -> void:
	if not _open():
		return

	_enter_channel(channel_id)
	if _log.take_own(message, settings().keep):
		_aim()
		changed.emit()
	else:
		_aim()
		await _keeper.renew(_newest)

	if message.posted_ms > _keeper.now_ms() + MOST_MS_BEHIND:
		# The phone has slept, and the wait goes by the time that comes with the base. This is last,
		# because the answers can bring news of another alliance.
		_keeper.read_base_again()


func _read_older() -> FourXResult:
	var channel := _log
	while not channel.is_known or channel.has_older(settings().keep):
		var is_newest := not channel.is_known
		var after := 0 if is_newest else channel.older_after()
		var query := "" if is_newest else ChatLog.AFTER % after
		var answer := await _keeper.look_up(_path() + query)
		if not answer.is_ok():
			if channel == _log and ChatPage.refused(answer.code(), 0):
				_lose_channel(answer.code())
			return FourXResult.refusal(answer.code(), answer.message())
		if not settings():
			# A new pack has closed it in the meantime.
			return FourXResult.refusal(ChatPage.NOT_ENABLED)

		var problems: Array[String] = []
		var page := _to_page(JsonRecord.of(answer.body, "", problems), _keeper.now_ms())
		if not problems.is_empty():
			return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0])
		_enter_channel(page.channel_id)
		if is_newest:
			# Whatever was known when it left, this is newer.
			channel = _log
			channel.take_newer(page, settings().keep)
		elif channel == _log and not channel.take_older(page, after):
			continue
		_aim()
		changed.emit()
		break

	if channel == _log:
		return FourXResult.success()
	return FourXResult.refusal(ChatPage.NOT_IN_ALLIANCE)


## The server has named the player's channel. Another one than before begins a list of its own.
func _enter_channel(channel_id: String) -> void:
	if _log.refusal or _log.channel_id not in ["", channel_id]:
		_begin_channel(channel_id)
	_log.channel_id = channel_id


func _begin_channel(channel_id: String) -> void:
	_log = ChatLog.new()
	_log.channel_id = channel_id
	_older = null


## Nobody may see any of it now.
func _lose_channel(refusal: String) -> void:
	_begin_channel("")
	_log.refusal = refusal
	_aim()
	changed.emit()


## Of the newest page.
func _path() -> String:
	return WHOLE_PATH % [_own_id(), _kind]


## Lets the next read ask for what is missing at the end.
func _aim() -> void:
	if _newest:
		_newest.reader.path = _path() + _log.query()


## What was written has nothing of the pack in it, so it stays while the chat is open.
func _follow_pack() -> void:
	if not settings():
		forget()
