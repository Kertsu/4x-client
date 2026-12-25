extends FourXConnection
## Writes down what a server answers, so that two servers can be compared.
##
## A line has everything that reaches the server and everything the client takes from the answer.
## Ids and secrets are different on every run, so they are numbered in the order they come up.
##
## The place of a base is up to chance too. The map of the tests has room for two, and seen in a
## mirror along its diagonal it is the same map. So it is written down as if the first base always
## had the place at the top right, by looking in that mirror when it has the other one.
##
## On another map three and more can play. Nobody can say who gets which place there, so those are
## left out.
##
## It listens to one player. They send one request at a time, so their lines have an order that
## every server keeps. Requests of two players can be under way at once, and then nobody can say
## whose answer comes first.

const AccountStatus := preload("res://addons/4x_client/account/account_status.gd")
const AnnouncementPage := preload("res://addons/4x_client/alliance/announcement_page.gd")
const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const ChatPage := preload("res://addons/4x_client/chat/chat_page.gd")
const DailyRewardStatus := preload("res://addons/4x_client/daily_reward/daily_reward_status.gd")
const DropTable := preload("res://addons/4x_client/drop/drop_table.gd")
const EventList := preload("res://addons/4x_client/event/event_list.gd")
const HelpList := preload("res://addons/4x_client/alliance/help_list.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const MapPiece := preload("res://addons/4x_client/map/map_piece.gd")
const Membership := preload("res://addons/4x_client/alliance/membership.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const OfferList := preload("res://addons/4x_client/store/offer_list.gd")
const PrizeList := preload("res://addons/4x_client/prize/prize_list.gd")
const QuestBoard := preload("res://addons/4x_client/quest/quest_board.gd")
const RankingPage := preload("res://addons/4x_client/event/ranking_page.gd")
const ReportList := preload("res://addons/4x_client/report/report_list.gd")
const RequestList := preload("res://addons/4x_client/alliance/request_list.gd")
const RewardList := preload("res://addons/4x_client/alliance/reward_list.gd")
const RollCounts := preload("res://addons/4x_client/drop/roll_counts.gd")
const ShownProfile := preload("res://addons/4x_client/profile/shown_profile.gd")
const Transcript := preload("transcript.gd")
const Unlocks := preload("res://addons/4x_client/profile/unlocks.gd")
const VipStatus := preload("res://addons/4x_client/vip/vip_status.gd")

## The orders about an alliance that are answered with it.
const ALLIANCE_ORDERS: Array[String] = [
	"approve", "description", "identity", "kick", "leader", "rank", "title"
]

const MANIFEST_PATH := "/content/manifest"
const PACK_FILES_PATH := "/content/files/"

const UUID_PATTERN := "(?i)([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})"
const WORLD_PATTERN := '(?:"map_world_id":"|worldId=)([^"& ]+)'
const AREA_PATTERN := "x=(\\d+)&y=(\\d+)&width=(\\d+)&height=(\\d+)"
## Where a base stands, as `_fields_of` writes it down.
const PLACE_PATTERN := '"place":\\[[\\d,]+\\]'
## The name of a base has the start of its id in it.
const NAME_PATTERN := "Base-([0-9a-f]+)"
const SECRET_PATTERN := '"(?:credential|refreshToken)":"([^"]+)"'

static var _pack := Pack.new(FourXPackFolder.new("res://tests/content"))

var _server: FourXConnection
var _exchanges: Array[Exchange] = []


## A request and what came back.
class Exchange:
	extends RefCounted
	var request: Request
	var answer: Answer


func _init(server: FourXConnection) -> void:
	_server = server
	server.doorbell_rang.connect(doorbell_rang.emit)


## Everything that `players` were answered: first all of one player, then all of the next. The same
## id has the same number everywhere. `has_places` is true on the map with room for two.
static func lines_of(players: Array[Transcript], has_places: bool = true) -> Array[String]:
	var lines: Array[String] = []
	var ids: Array[String] = []
	var is_mirrored := has_places and _is_mirrored(players)
	for index: int in players.size():
		var speaker := "" if index == 0 else "player %d: " % (index + 1)
		for exchange: Exchange in players[index]._exchanges:
			var line := _line_of(exchange, is_mirrored)
			if not has_places:
				line = RegEx.create_from_string(PLACE_PATTERN).sub(line, '"place":"any"', true)
			lines.append(speaker + _number_ids(line, ids))
	return lines


## Where `lines` are not like those of the engine. Empty when they are the same.
static func find_difference(lines: Array[String], engine_lines: Array) -> String:
	for index: int in mini(lines.size(), engine_lines.size()):
		if lines[index] != engine_lines[index]:
			var both := [index + 1, lines[index], engine_lines[index]]
			return "Answer %d is\n%s\nand not like the engine\n%s" % both

	if lines.size() != engine_lines.size():
		return "%d answers, and the engine gave %d" % [lines.size(), engine_lines.size()]
	return ""


func address() -> String:
	return _server.address()


func listen(request: Request) -> LiveLine:
	return _server.listen(request)


func send(request: Request) -> Answer:
	var exchange := Exchange.new()
	exchange.request = request
	exchange.answer = await _server.send(request)
	_exchanges.append(exchange)
	return exchange.answer


static func _is_mirrored(players: Array[Transcript]) -> bool:
	for player: Transcript in players:
		for exchange: Exchange in player._exchanges:
			var state := _take(exchange.request, JsonRecord.of(exchange.answer.body, "", []))
			if state is BaseState:
				var base: BaseState = state
				return base.place.position.x < base.place.position.y

	return false


## With the ids as they are.
static func _line_of(exchange: Exchange, is_mirrored: bool) -> String:
	var request := exchange.request
	var path := request.path
	if path.begins_with(PACK_FILES_PATH):
		path = PACK_FILES_PATH + "any"
	if is_mirrored:
		path = RegEx.create_from_string(AREA_PATTERN).sub(path, "x=$2&y=$1&width=$4&height=$3")
	var line := "%s %s" % [request.method, path]
	if request.key:
		line += " key %s" % request.key
	if request.body != null:
		line += " %s" % JSON.stringify(request.body)

	return "%s -> %s" % [line, _describe(request, exchange.answer, is_mirrored)]


static func _describe(request: Request, answer: Answer, is_mirrored: bool) -> String:
	if not answer.is_ok():
		var code := ("%s %s" % [answer.code(), answer.body.get("reason", "")]).strip_edges()
		return "%d %s, wait %d" % [answer.status, code, answer.retry_after_seconds]

	if request.path.begins_with("/auth/") or request.path == "/accounts/me/bases":
		# Only about who the player is.
		return str(answer.status)

	if request.path.begins_with("/content/"):
		return "%d %s" % [answer.status, JSON.stringify(_content_of(request, answer))]

	# An answer that `_take` doesn't know, or takes for something else, is written down whole, so that
	# nothing in it is left out unnoticed.
	var problems: Array[String] = []
	var taken := _take(request, JsonRecord.of(answer.body, "", problems))
	var fields := _fields_of(taken, is_mirrored) if taken and problems.is_empty() else answer.body
	if request.is_action() and request.path.ends_with("/sign-in"):
		fields["vip_points"] = answer.body.get("vipPoints")
	if answer.body.has("opened"):
		# What came out of an item is beside the base.
		fields["opened"] = answer.body.opened
	if request.is_action() and request.path.ends_with("/messages"):
		# The client also takes from it which chat it is.
		fields["channel"] = answer.body.channel
	if request.path.ends_with("/events"):
		# The client goes by the times. This holds them against the server's own word.
		var events: Array = answer.body.events
		fields["states"] = events.map(func(event: Dictionary) -> String: return event.state)
	return "%d %s" % [answer.status, JSON.stringify(fields)]


## A file of the pack as it is, and of the manifest all but the keys and the hash, which are other
## ones on every server.
static func _content_of(request: Request, answer: Answer) -> Dictionary:
	if request.path != MANIFEST_PATH:
		return answer.body

	var files: Dictionary = answer.body.files
	var paths := files.keys()
	paths.sort()
	return {"id": answer.body.id, "version": answer.body.version, "files": paths}


## What the client makes of the answer, or null.
static func _take(request: Request, content: JsonRecord) -> Object:
	if request.path == "/accounts/me":
		return AccountStatus.of(content, 0)

	if request.path.begins_with("/bases/") and request.path.ends_with("/sign-in"):
		if request.is_action():
			return FourXReward.of(content)
		return DailyRewardStatus.of(content, 0, 0)

	if request.path.get_slice("?", 0).ends_with("/leaderboard"):
		return RankingPage.of(content, 0)

	if "/events/" in request.path:
		return FourXReward.of(content)

	if "/prizes" in request.path:
		if request.is_action():
			return FourXReward.of(content)
		return PrizeList.of(content, 0)

	if "/quests" in request.path:
		if request.is_action():
			return FourXReward.of(content)
		return QuestBoard.of(content, 0)

	if request.path.ends_with("/profile"):
		return ShownProfile.of(content, 0)

	if request.path.ends_with("/profile/unlocks"):
		return Unlocks.of(content, 0)

	if (
		request.path.begins_with("/alliances/")
		or request.path.get_slice("/alliance/", 1) in ALLIANCE_ORDERS
		or (request.path.ends_with("/alliance") and request.is_action())
	):
		return FourXAlliance.of(content, "")

	if (
		request.path.ends_with("/alliance")
		or request.path.ends_with("/alliance/leave")
		or request.path.ends_with("/alliance/disband")
	):
		return Membership.of(content, 0, "")

	if request.path.ends_with("/alliance/requests") or request.path.ends_with("/alliance/reject"):
		return RequestList.of(content, 0)

	if request.path.get_slice("?", 0).ends_with("/alliance/announcements"):
		if request.is_action():
			return FourXAnnouncement.of(content)
		return AnnouncementPage.of(content, 0)

	if request.path.ends_with("/alliance/rewards"):
		return RewardList.of(content, 0)

	if request.path.ends_with("/alliance/rewards/claim"):
		return FourXReward.of(content)

	if request.path.ends_with("/alliance/build-help"):
		if request.is_action():
			return FourXHelpRequest.of(content, "")
		return HelpList.of(content, 0, "")

	if request.path.get_slice("?", 0).ends_with("/messages"):
		if request.is_action():
			return FourXChatMessage.of(content, "")
		return ChatPage.of(content, 0, "")

	if request.path.begins_with("/map?"):
		return MapPiece.of(content, content.moment_ms("asOf"), _pack, "")

	if request.path.begins_with("/drops/"):
		return DropTable.of(content, 0)

	if request.path.ends_with("/drops"):
		return RollCounts.of(content, 0)

	if request.path.ends_with("/store"):
		return OfferList.of(content, 0)

	if request.path.ends_with("/events"):
		return EventList.of(content, 0)

	if request.path.ends_with("/reports") or request.path.ends_with("/reports/read"):
		return ReportList.of(content, 0, func(_after_ms: int) -> int: return ReportList.NEVER_MS)

	if request.path.ends_with("/vip"):
		return VipStatus.of(content, 0, 0)

	return BaseState.of(content) if content.has("resources") else null


## The variables of an object, and of the objects in them.
static func _fields_of(object: Object, is_mirrored: bool) -> Dictionary:
	var fields := {}
	for property: Dictionary in object.get_property_list():
		var usage: int = property.usage
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: String = property.name
			fields[name] = _plain(object.get(name), is_mirrored)
	if object is Membership:
		# They are the members once more, in the order of ids that are random.
		fields.erase("ally_ids")
		fields.erase("hierarchy")
	if object is FourXChatMessage:
		# Everything is there once more without the underscore.
		for name: String in fields.keys():
			if name.begins_with("_"):
				fields.erase(name)
	if object is MapPiece:
		# By their place, like the engine, but the mirror has changed that.
		var bases: Array = fields["bases"]
		bases.sort_custom(
			func(left: Dictionary, right: Dictionary) -> bool: return left["tiles"] < right["tiles"]
		)
	return fields


static func _plain(value: Variant, is_mirrored: bool) -> Variant:
	if value is Array:
		var entries: Array = value
		return entries.map(_plain.bind(is_mirrored))
	if value is Dictionary:
		var by_key: Dictionary = value
		var plain := {}
		for key: Variant in by_key:
			plain[key] = _plain(by_key[key], is_mirrored)
		return plain
	if value is Object:
		var object: Object = value
		return _fields_of(object, is_mirrored)
	if value is Rect2i:
		var tiles: Rect2i = value
		return _numbers_of(tiles.position, is_mirrored) + _numbers_of(tiles.size, is_mirrored)
	if value is Vector2i:
		var tile: Vector2i = value
		return _numbers_of(tile, is_mirrored)
	return value


static func _numbers_of(tile: Vector2i, is_mirrored: bool) -> Array[int]:
	return [tile.y, tile.x] if is_mirrored else [tile.x, tile.y]


## `ids` has those that came up before, and gets the new ones.
static func _number_ids(line: String, ids: Array[String]) -> String:
	# Every scenario has a world to itself, so there is only one to tell of.
	for found: RegExMatch in RegEx.create_from_string(WORLD_PATTERN).search_all(line):
		line = line.replace(found.get_string(1), "the world")
	# Secrets first, because the engine's have an id in them.
	for pattern: String in [SECRET_PATTERN, UUID_PATTERN]:
		for found: RegExMatch in RegEx.create_from_string(pattern).search_all(line):
			var id := found.get_string(1)
			if pattern == UUID_PATTERN:
				# It is the same one in capital letters.
				id = id.to_lower()
			if id not in ids:
				ids.append(id)
			line = line.replace(found.get_string(1), "#%d" % (ids.find(id) + 1))
	for found: RegExMatch in RegEx.create_from_string(NAME_PATTERN).search_all(line):
		for id: String in ids:
			if id.begins_with(found.get_string(1)):
				line = line.replace(found.get_string(), "Base-#%d" % (ids.find(id) + 1))
	return line
