class_name FourXChat
extends FourXPart
## What players write to everybody in their world, and to everybody in their alliance. It is
## [member FourXClient.chat].
##
## There are two chats, [constant WORLD] and [constant ALLIANCE], and every method takes one of
## them. The content pack says which of them a game has.
##
## A chat is read only while somebody asks about it here, so ask a few times a second while the
## player looks at it. Then what others write shows within a few seconds, and
## [signal FourXPart.changed] tells when the client has looked. That is for both chats, also when
## nothing is new.

## The chat of everybody whose base began in the same world.
const WORLD := "world"
## The chat of the player's alliance. Another alliance has another one, and somebody in none has
## none.
const ALLIANCE := "alliance"

const ChatLog := preload("chat_log.gd")
const ChatPage := preload("chat_page.gd")
const ChatRoom := preload("chat_room.gd")
const ChatRules := preload("chat_rules.gd")
const Pack := preload("../pack/pack.gd")
const VipStanding := preload("../vip/vip_standing.gd")

const MS_PER_SECOND := 1000.0

var _pack: Pack
var _vip: VipStanding
var _rooms: Dictionary[String, ChatRoom] = {}


## [param of_alliance] is the chat of the alliance, which hears elsewhere that there is another one.
func _init(keeper: PartKeeper, pack: Pack, vip: VipStanding, of_alliance: ChatRoom) -> void:
	super(keeper)
	_pack = pack
	_vip = vip
	_rooms[WORLD] = ChatRoom.new(keeper, pack, WORLD)
	_rooms[ALLIANCE] = of_alliance
	for room: ChatRoom in _rooms.values():
		room.changed.connect(changed.emit)


## Whether the game has this chat, by its content pack. While it is false, there is nothing to show
## or to write.
func is_open(kind: String) -> bool:
	return kind in _rooms and _rooms[kind].settings() != null


## Whether the server has told what is in this chat, or that the player has none because they are in
## no alliance. While it is false, empty [method messages] don't mean that nobody has written.
## Asking this also makes the client read them.
##
## Without [param kind], it is about every chat that the game has.
func is_known(kind: String = "") -> bool:
	if not kind:
		var unknown := _rooms.keys().filter(
			func(each: String) -> bool: return is_open(each) and not is_known(each)
		)
		return _keeper.find_base() != null and unknown.is_empty()

	var known := _ask(kind)
	return known.is_known or known.refusal != ""


## What is written in this chat, the oldest first. Nothing is missing in between. The newest 50 come
## by themselves, and those before them with [method older_messages]. Empty in a chat that the
## player doesn't have, and until [method is_known].
##
## New ones join at the end. The server keeps as many as the content pack says, and there are never
## more here. After a long time without a look, or without a connection, the server can have
## forgotten what came right after the last one here. Then the list begins anew with the newest.
func messages(kind: String) -> Array[FourXChatMessage]:
	return _ask(kind).messages.duplicate()


## Whether the server has older ones than those in [method messages]. Show the button for
## [method older_messages] while it is true, or call that when the player gets to the top.
func has_older_messages(kind: String) -> bool:
	return is_open(kind) and _ask(kind).has_older(_rooms[kind].settings().keep)


## Puts up to 50 older ones before those in [method messages]. They are there when the result comes.
## Before [method is_known], these are the newest. Without any, it is ok and nothing is sent. A
## second call in the meantime waits for the same ones.
##
## Refusals, besides [constant FourXResult.NO_ANSWER], [constant FourXResult.NOT_SIGNED_IN],
## [constant FourXResult.ANSWER_UNREADABLE] and [code]SERVER_BUSY[/code]. The list stays as it was
## after those, so call it again:
## [br]- [code]NOT_ENABLED[/code]: the game doesn't have this chat.
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none, or has left this one in the meantime.
func older_messages(kind: String) -> FourXResult:
	if kind not in _rooms:
		return FourXResult.refusal(ChatPage.NOT_ENABLED)

	return await _rooms[kind].read_older()


## Everything that keeps the player from writing this with [method post]. Empty when the client sees
## nothing. The first entry has the reason the server would give. Ask it while the player writes:
## [code]CHAT_TEXT_TOO_LONG[/code] says how long the text is and may be, and
## [code]CHAT_RATE_LIMITED[/code] how many seconds are left, as in [method time_to_post].
##
## This reads the chat, too. Until [method is_known], the client doesn't know whether the player is
## in an alliance, and until [member FourXClient.vip] is known, a VIP level that the chat asks for
## isn't here.
func missing_for_posting(kind: String, text: String) -> Array[FourXMissing]:
	var base := _keeper.find_base()
	if not base:
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	var known := _ask(kind)
	var is_closed := not is_open(kind) or known.refusal == ChatPage.NOT_ENABLED
	var vip := _vip.find_status()
	return ChatRules.missing(
		_pack,
		null if is_closed else _rooms[kind].settings(),
		base,
		text,
		known.refusal != ChatPage.NOT_IN_ALLIANCE,
		known.last_post_ms,
		vip.level if vip else _pack.vip.last_level(),
		_keeper.now_ms()
	)


## Seconds until the player may write in this chat again. 0 when they may, as far as the client can
## tell, and in a chat that they don't have. The other chat has a wait of its own.
##
## The wait counts from the player's last message in this chat. After a restart, the client finds
## that among those it reads. Only when it isn't there, for example because many others have written
## since, the server refuses with [code]CHAT_RATE_LIMITED[/code] and this stays 0.
func time_to_post(kind: String) -> float:
	if not is_open(kind) or not _keeper.find_base():
		return 0.0

	var last_post_ms := _ask(kind).last_post_ms
	var left_ms := ChatRules.wait_ms(_rooms[kind].settings(), last_post_ms, _keeper.now_ms())
	return left_ms / MS_PER_SECOND


## Writes in this chat. When the result comes, it is the last of [method messages], or others have
## written since. Only if the connection fails right after it was posted, the result comes half a
## minute later without that. The text is plain and can have several lines. Spaces at its ends don't
## count. Nobody can change it or take it back.
##
## After [constant FourXResult.NO_ANSWER] it may be there, so look at [method messages] before you
## let the player send the same again.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]NOT_ENABLED[/code]: the game doesn't have this chat.
## [br]- [code]INVALID_CHAT_TEXT[/code]: there is nothing in it that shows.
## [br]- [code]CHAT_TEXT_TOO_LONG[/code]: it has more characters than the content pack allows. Most
## emojis count as one, and those that are put together from several as that many.
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]CHAT_REQUIREMENTS_NOT_MET[/code]: the player needs another building, research or VIP
## level first.
## [br]- [code]CHAT_RATE_LIMITED[/code]: the player wrote here a moment ago.
func post(kind: String, text: String) -> FourXResult:
	if kind not in _rooms:
		return FourXResult.refusal(ChatPage.NOT_ENABLED)

	return await _rooms[kind].post(text)


func _ask(kind: String) -> ChatLog:
	return _rooms[kind].ask() if kind in _rooms else ChatLog.new()
