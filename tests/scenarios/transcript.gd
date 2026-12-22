extends FourXConnection
## Writes down what a server answers, so that two servers can be compared.
##
## A line has everything that reaches the server and everything the client takes from the answer.
## Ids and secrets are different on every run, so they are numbered in the order they come up.

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")

const UUID_PATTERN := "([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})"
const SECRET_PATTERN := '"(?:credential|refreshToken)":"([^"]+)"'

var lines: Array[String] = []

var _server: FourXConnection
## Secrets first, because the engine's have an id in them.
var _patterns: Array[RegEx] = [
	RegEx.create_from_string(SECRET_PATTERN), RegEx.create_from_string(UUID_PATTERN)
]
var _ids: Array[String] = []


func _init(server: FourXConnection) -> void:
	_server = server
	server.doorbell_rang.connect(doorbell_rang.emit)


func address() -> String:
	return _server.address()


func send(request: Request) -> Answer:
	var answer: Answer = await _server.send(request)
	var line := "%s %s" % [request.method, request.path]
	if request.key:
		line += " key %s" % request.key
	if request.body != null:
		line += " %s" % JSON.stringify(request.body)

	lines.append(_number_ids("%s -> %s" % [line, _describe(answer)]))
	return answer


func _describe(answer: Answer) -> String:
	if not answer.is_ok():
		var code := ("%s %s" % [answer.code(), answer.body.get("reason", "")]).strip_edges()
		return "%d %s, wait %d" % [answer.status, code, answer.retry_after_seconds]
	if not answer.body.has("resources"):
		return str(answer.status)

	var state := BaseState.of(JsonRecord.of(answer.body, "", []))
	return "%d %s" % [answer.status, JSON.stringify(_fields_of(state))]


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


func _number_ids(line: String) -> String:
	for pattern: RegEx in _patterns:
		for found: RegExMatch in pattern.search_all(line):
			var id := found.get_string(1)
			if id not in _ids:
				_ids.append(id)
			line = line.replace(id, "#%d" % (_ids.find(id) + 1))
	return line
