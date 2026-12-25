extends RefCounted
## The chats on the fake server, by the engine's rules and with its answers.

const Answer := preload("../connection/answer.gd")
const ChatPage := preload("../chat/chat_page.gd")
const ChatRules := preload("../chat/chat_rules.gd")
const ChatSettings := preload("../pack/chat_settings.gd")
const FakeAlliances := preload("fake_alliances.gd")
const FakePlayer := preload("fake_player.gd")
const FakeProfiles := preload("fake_profiles.gd")
const IsoTime := preload("../shared/iso_time.gd")
const JsonText := preload("../shared/json_text.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")
const Uuid := preload("../shared/uuid.gd")

const FOUND := 200
const BAD_REQUEST := 400
const FORBIDDEN := 403
const CONFLICT := 409

const WORLD := "world"
const ALLIANCE := "alliance"
const MESSAGES := "messages"
const AFTER := "?after="
## Whole numbers up to here are exact in the engine.
const LARGEST_SEQ := 9_007_199_254_740_991

var _pack: Pack
var _alliances: FakeAlliances
var _profiles: FakeProfiles
## There is one world here.
var _world: Channel
## By the id of the alliance. That of one that has ended stays, but nobody gets there any more.
var _of_alliances: Dictionary[String, Channel] = {}


class Channel:
	extends RefCounted
	## As the engine names it.
	var view: Dictionary
	## With the fields of the engine's answers, the oldest first.
	var messages: Array[Dictionary] = []
	var last_seq := 0
	## When each base posted last, by its id.
	var posted_ms: Dictionary[String, int] = {}

	func _init(named: Dictionary) -> void:
		view = named


func _init(pack: Pack, alliances: FakeAlliances, profiles: FakeProfiles, world_id: String) -> void:
	_pack = pack
	_alliances = alliances
	_profiles = profiles
	_world = Channel.new({"kind": WORLD, "worldId": world_id})


## `where` is the path under the base. Null for one that isn't about a chat.
func answer(base_id: String, where: String) -> Answer:
	var steps := where.get_slice(AFTER, 0).split("/")
	if steps.size() != 3 or steps[0] != "chat" or steps[2] != MESSAGES:
		return null
	if steps[1] not in [WORLD, ALLIANCE]:
		return _refuse("BAD_REQUEST")

	var after := where.get_slice(AFTER, 1) if AFTER in where else ""
	if AFTER in where and not _is_seq(after):
		return _refuse("BAD_REQUEST")
	var settings := _pack.chat.find(steps[1])
	if not settings:
		return _refuse("NOT_ENABLED")
	var channel := _find_channel(base_id, steps[1])
	if not channel:
		return _refuse("NOT_IN_ALLIANCE")

	return _give(_page_to_view(channel, settings, after.to_int() if after else -1))


## Whether `request` is a post. `steps` is its path under the base.
func has(request: Request, steps: PackedStringArray) -> bool:
	return (
		request.method == Request.POST
		and steps.size() == 3
		and steps[1] in [WORLD, ALLIANCE]
		and steps[2] == MESSAGES
	)


## Posts, with the engine's answer in the results of `player`. Null when it has.
func take(player: FakePlayer, request: Request, steps: PackedStringArray, now_ms: int) -> Answer:
	var base := player.base.settled_to(now_ms)
	var channel := _find_channel(base.id, steps[1])
	var last_post_ms := ChatRules.NEVER_MS
	if channel:
		last_post_ms = channel.posted_ms.get(base.id, ChatRules.NEVER_MS)
	var text: String = request.body.text
	var missing := ChatRules.missing(
		_pack,
		_pack.chat.find(steps[1]),
		base.to_state(),
		text,
		channel != null,
		last_post_ms,
		base.vip_level(),
		now_ms
	)
	if not missing.is_empty():
		return _refuse(missing[0].reason)

	player.results[request.key] = _add(channel, steps[1], base.id, text, now_ms)
	return null


## Lets any base post, without asking what it has or how long it waits. Gives the code that the
## server would refuse another base with, or an empty text.
func put(base_id: String, kind: String, text: String, now_ms: int) -> String:
	var settings := _pack.chat.find(kind)
	if not settings:
		return "NOT_ENABLED"
	var fault := ChatRules.fault_of(settings, text)
	if fault:
		return fault.reason
	var channel := _find_channel(base_id, kind)
	if not channel:
		return "NOT_IN_ALLIANCE"

	_add(channel, kind, base_id, text, now_ms)
	return ""


## Gives what a base has written the name that it has now, as the engine does for a deleted account.
func rename_author(base_id: String) -> void:
	var channels: Array[Channel] = [_world]
	channels.append_array(_of_alliances.values())
	for channel: Channel in channels:
		for message: Dictionary in channel.messages:
			if message.authorBaseId == base_id:
				message.author.name = _profiles.to_view(base_id).name


## Null for the chat of an alliance when the base is in none.
func _find_channel(base_id: String, kind: String) -> Channel:
	if kind == WORLD:
		return _world

	var alliance := _alliances.find_of(base_id)
	if not alliance:
		return null
	if alliance.id not in _of_alliances:
		_of_alliances[alliance.id] = Channel.new({"kind": ALLIANCE, "allianceId": alliance.id})
	return _of_alliances[alliance.id]


## Gives the new message, for the engine's answer.
func _add(channel: Channel, kind: String, base_id: String, text: String, now_ms: int) -> Dictionary:
	var profile := _profiles.to_view(base_id)
	channel.last_seq += 1
	channel.posted_ms[base_id] = now_ms
	var message := {
		"id": Uuid.random(),
		"channel": channel.view,
		"seq": channel.last_seq,
		"kind": "text",
		"authorBaseId": base_id,
		"author":
		{
			"name": profile.name,
			"avatar": profile.avatar,
			"frame": profile.frame,
			"allianceTag": profile.allianceTag,
		},
		"text": ChatRules.trimmed(text),
		"postedAt": IsoTime.from_unix_ms(now_ms),
	}
	channel.messages.append(message)
	channel.messages = channel.messages.slice(-_pack.chat.find(kind).keep)
	return message.duplicate(true)


## `after` is below 0 for the newest page.
func _page_to_view(channel: Channel, settings: ChatSettings, after: int) -> Dictionary:
	var kept := channel.messages.slice(-settings.keep)
	var next := channel.last_seq
	if after >= 0:
		kept = kept.filter(func(message: Dictionary) -> bool: return message.seq > after)
		kept = kept.slice(0, ChatPage.MOST_MESSAGES)
		next = kept[-1].seq if not kept.is_empty() else mini(after, channel.last_seq)
	return {
		"channel": channel.view,
		"messages": kept.slice(-ChatPage.MOST_MESSAGES),
		"next": next,
		"lastSeq": channel.last_seq,
	}


func _is_seq(text: String) -> bool:
	return RegEx.create_from_string("^\\d+$").search(text) and text.to_int() <= LARGEST_SEQ


func _give(content: Dictionary) -> Answer:
	return Answer.of(FOUND, JsonText.of(content, true))


func _refuse(code: String) -> Answer:
	var statuses := {
		"BAD_REQUEST": BAD_REQUEST,
		"INVALID_CHAT_TEXT": BAD_REQUEST,
		"CHAT_TEXT_TOO_LONG": BAD_REQUEST,
		"CHAT_REQUIREMENTS_NOT_MET": FORBIDDEN,
	}
	var status: int = statuses.get(code, CONFLICT)
	return Answer.of(status, JSON.stringify({"error": code, "message": "refused for the chat"}))
