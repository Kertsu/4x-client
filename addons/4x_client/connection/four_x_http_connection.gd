class_name FourXHttpConnection
extends FourXConnection
## The way to a real 4x-engine server.

const JsonText := preload("../shared/json_text.gd")
const WebSocketLine := preload("web_socket_line.gd")

const METHODS: Dictionary[String, HTTPClient.Method] = {
	Request.GET: HTTPClient.METHOD_GET,
	Request.POST: HTTPClient.METHOD_POST,
	Request.PUT: HTTPClient.METHOD_PUT,
	Request.PATCH: HTTPClient.METHOD_PATCH,
	Request.DELETE: HTTPClient.METHOD_DELETE,
}

const NOT_STORED := "no-store"

const LOCALHOST := "localhost"
const LOCALHOST_IPV4 := "127.0.0.1"

## How long to wait for an answer. Enough for a slow phone network, and short enough to notice a
## dead one.
var timeout_seconds := 10.0

## Whether the client keeps a WebSocket open, on which the server tells at once what is new in the
## player's alliance. Without it, everything still comes, but only when the client asks again, up to
## half a minute later. Turn it off before [method FourXClient.sign_in] for a server that has no
## live updates. The client gets by with such a server, too, but Godot logs an error every time that
## it is refused. Browsers can't have them, so turn it off for a game on the web, too.
var has_live_updates := true

var _url: String


## [param url] is where the engine runs, such as [code]https://play.example.com[/code].
func _init(url: String) -> void:
	_url = url.rstrip("/")

	# The engine listens on IPv4. Godot goes to the IPv6 address of localhost first and stops there.
	var host := _url.get_slice("://", 1).get_slice("/", 0).get_slice(":", 0)
	if host == LOCALHOST:
		_url = _url.replace("://" + LOCALHOST, "://" + LOCALHOST_IPV4)


func address() -> String:
	return _url


func send(request: Request) -> Answer:
	var completed: Array = await _start(request).request_completed
	var result: HTTPRequest.Result = completed[0]
	var status: int = completed[1]
	var answer_headers: PackedStringArray = completed[2]
	var answer_body: PackedByteArray = completed[3]
	if result not in [HTTPRequest.RESULT_SUCCESS, HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED]:
		return Answer.none()

	var answer := Answer.of(
		status, answer_body.get_string_from_utf8(), _find_header(answer_headers, "retry-after")
	)
	answer.bytes = answer_body
	# What a cache may keep can be of an older pack.
	if _find_header(answer_headers, "cache-control").contains(NOT_STORED):
		answer.pack_hash = _find_header(answer_headers, "x-pack-hash")
	return answer


func listen(request: Request) -> LiveLine:
	if not has_live_updates:
		return null

	# The same address with another scheme: `ws` for `http`, and `wss` for `https`.
	var scheme := "wss" if _url.to_lower().begins_with("https:") else "ws"
	var url := scheme + _url.substr(_url.find("://")) + request.path
	return WebSocketLine.new(url, _headers_of(request))


## Sends are the only thing here that needs a node. It hangs at the root, so that changing scenes
## doesn't end it, and frees itself when it is done, whether or not anyone still waits for it.
func _start(request: Request) -> HTTPRequest:
	var http := HTTPRequest.new()
	http.timeout = timeout_seconds
	http.process_mode = Node.PROCESS_MODE_ALWAYS
	# The engine never redirects. Following one would hand the player's token to someone else.
	http.max_redirects = 0
	http.request_completed.connect(http.queue_free.unbind(4))

	var url := _url + request.path
	var headers := _headers_of(request)
	var body := "" if request.body == null else JsonText.of(request.body)
	var method := METHODS[request.method]
	http.ready.connect(
		func() -> void:
			if http.request(url, headers, method, body) != OK:
				http.request_completed.emit(HTTPRequest.RESULT_CANT_CONNECT, 0, [], [])
	)

	var tree: SceneTree = Engine.get_main_loop()
	# Deferred, because the root can't take a child while a scene is being set up.
	tree.root.add_child.call_deferred(http)
	return http


func _headers_of(request: Request) -> PackedStringArray:
	var headers: PackedStringArray = []
	if request.token:
		headers.append("Authorization: Bearer %s" % request.token)
	if request.app:
		headers.append("X-Client-Platform: %s" % request.app.platform)
		# The server takes one that it can't read for none.
		if request.app.has_readable_version():
			headers.append("X-Client-Version: %s" % request.app.version)
	if request.key:
		headers.append("Idempotency-Key: %s" % request.key)
	if request.body != null:
		headers.append("Content-Type: application/json")
	return headers


## `name` in small letters. Empty when the answer doesn't have it.
func _find_header(headers: PackedStringArray, name: String) -> String:
	for header: String in headers:
		if header.get_slice(":", 0).to_lower() == name:
			return header.substr(header.find(":") + 1).strip_edges()
	return ""
