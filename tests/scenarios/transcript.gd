extends FourXConnection
## Writes down what a server answers, so that two servers can be compared.
##
## A line has everything that reaches the server and everything the client takes from the answer.
## Ids and secrets are different on every run, so they are numbered in the order they come up.
##
## It listens to one player. They send one request at a time, so their lines have an order that
## every server keeps. Requests of two players can be under way at once, and then nobody can say
## whose answer comes first.

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const DailyRewardStatus := preload("res://addons/4x_client/daily_reward/daily_reward_status.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const Transcript := preload("transcript.gd")

const UUID_PATTERN := "([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})"
const SECRET_PATTERN := '"(?:credential|refreshToken)":"([^"]+)"'

var _server: FourXConnection
## With the ids as they are.
var _lines: Array[String] = []


func _init(server: FourXConnection) -> void:
	_server = server
	server.doorbell_rang.connect(doorbell_rang.emit)


## Everything that `players` were answered: first all of one player, then all of the next. The same
## id has the same number everywhere.
static func lines_of(players: Array[Transcript]) -> Array[String]:
	var lines: Array[String] = []
	var ids: Array[String] = []
	for index: int in players.size():
		var speaker := "" if index == 0 else "player %d: " % (index + 1)
		for line: String in players[index]._lines:
			lines.append(speaker + _number_ids(line, ids))
	return lines


func address() -> String:
	return _server.address()


func send(request: Request) -> Answer:
	var answer: Answer = await _server.send(request)
	var line := "%s %s" % [request.method, request.path]
	if request.key:
		line += " key %s" % request.key
	if request.body != null:
		line += " %s" % JSON.stringify(request.body)

	_lines.append("%s -> %s" % [line, _describe(request, answer)])
	return answer


func _describe(request: Request, answer: Answer) -> String:
	if not answer.is_ok():
		var code := ("%s %s" % [answer.code(), answer.body.get("reason", "")]).strip_edges()
		return "%d %s, wait %d" % [answer.status, code, answer.retry_after_seconds]

	var taken := _take(request, JsonRecord.of(answer.body, "", []))
	return (
		"%d %s" % [answer.status, JSON.stringify(_fields_of(taken))]
		if taken
		else str(answer.status)
	)


## What the client makes of the answer. Null for one that is only about who the player is.
func _take(request: Request, content: JsonRecord) -> Object:
	if request.path.begins_with("/bases/") and request.path.ends_with("/sign-in"):
		if request.is_action():
			return FourXReward.of(content)
		return DailyRewardStatus.of(content, 0, 0)

	return BaseState.of(content) if content.has("resources") else null


## The variables of an object, and of the objects in them.
func _fields_of(object: Object) -> Dictionary:
	var fields := {}
	for property: Dictionary in object.get_property_list():
		var usage: int = property.usage
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: String = property.name
			fields[name] = _plain(object.get(name))
	return fields


func _plain(value: Variant) -> Variant:
	if value is Array:
		var entries: Array = value
		return entries.map(_plain)
	if value is Object:
		var object: Object = value
		return _fields_of(object)
	return value


## `ids` has those that came up before, and gets the new ones.
static func _number_ids(line: String, ids: Array[String]) -> String:
	# Secrets first, because the engine's have an id in them.
	for pattern: String in [SECRET_PATTERN, UUID_PATTERN]:
		for found: RegExMatch in RegEx.create_from_string(pattern).search_all(line):
			var id := found.get_string(1)
			if id not in ids:
				ids.append(id)
			line = line.replace(id, "#%d" % (ids.find(id) + 1))
	return line
