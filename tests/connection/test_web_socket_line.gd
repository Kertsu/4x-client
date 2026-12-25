extends GutTest
## The lines of a real connection, to a server on this computer.

const LiveLine := preload("res://addons/4x_client/connection/live_line.gd")
const Request := preload("res://addons/4x_client/connection/request.gd")
const TinyHttpServer := preload("res://tests/support/tiny_http_server.gd")
const TinyWebSocketServer := preload("res://tests/support/tiny_web_socket_server.gd")
const WebSocketLine := preload("res://addons/4x_client/connection/web_socket_line.gd")

const LONGEST_WAIT_SECONDS := 5.0
const SECRET := "the-secret-token"

## What Godot logs on macOS, and not every time, when it sets an option of a connection that nobody
## has taken.
const NO_DELAY_WARNING := "Unable to set TCP no delay option."

var server: TinyWebSocketServer
var line: LiveLine
var told: Array[Dictionary]
var codes: Array[int]


func before_each() -> void:
	server = TinyWebSocketServer.new()
	add_child_autofree(server)
	server.start()
	told = []
	codes = []


func after_each() -> void:
	if line:
		line.close()
	line = null
	# The node that asks the socket is gone a moment later.
	await wait_physics_frames(3)


func test_tells_what_the_server_says() -> void:
	await _open()
	server.peers[0].send_text('{"type": "hello"}')
	server.peers[0].send_text('{"type": "member.joined", "cursor": 3}')
	await _until(func() -> bool: return told.size() == 2)
	assert_eq(told, [{"type": "hello"}, {"type": "member.joined", "cursor": 3.0}])
	assert_eq(server.peers[0].get_requested_url().trim_prefix("ws://"), _host() + "/live?baseId=b")


func test_sends_the_token_and_the_app_like_any_request() -> void:
	var refusing := _start_refusing("401 Unauthorized")
	_listen(refusing.url())
	await _until(func() -> bool: return not refusing.received.is_empty())
	var request := refusing.received[0]
	assert_string_starts_with(request, "GET /live?baseId=b HTTP/1.1\r\n")
	assert_string_contains(request, "\r\nAuthorization: Bearer %s\r\n" % SECRET)
	assert_string_contains(request, "\r\nX-Client-Platform: android\r\n")
	assert_string_contains(request, "\r\nX-Client-Version: 1.4.0\r\n")
	assert_eq(request.count(SECRET), 1, "the address doesn't have it")
	await _until(func() -> bool: return codes.size() == 1)
	_expect_logged_refusal("401")


## Godot doesn't say which status the refusal had.
func test_ends_when_the_server_refuses_it() -> void:
	var refusing := _start_refusing("404 Not Found")
	_listen(refusing.url())
	await _until(func() -> bool: return codes.size() == 1)
	assert_eq([codes, told], [[LiveLine.NO_CODE], []])
	_expect_logged_refusal("404")


func test_ends_when_nobody_is_there() -> void:
	var url := server.url()
	server._server.stop()
	_listen(url)
	await _until(func() -> bool: return codes.size() == 1)
	assert_eq(codes, [LiveLine.NO_CODE])
	_let_no_delay_warning_through()


## On a computer without that warning, nothing else shows that it is let through, and only that.
func test_lets_only_the_warning_of_macos_through() -> void:
	_log(NO_DELAY_WARNING, Logger.ERROR_TYPE_WARNING)
	_let_no_delay_warning_through()
	assert_eq(_unexpected_errors(), 0)

	_log("Another warning.", Logger.ERROR_TYPE_WARNING)
	_log(NO_DELAY_WARNING, Logger.ERROR_TYPE_ERROR)
	_let_no_delay_warning_through()
	assert_eq(_unexpected_errors(), 2)
	for error: GutTrackedError in get_errors():
		error.handled = true


func test_says_why_the_server_closed_it() -> void:
	for code: int in [1000, 4000, 4001, 4002]:
		await _open()
		codes.clear()
		server.peers[-1].close(code, "a reason")
		await _until(func() -> bool: return codes.size() == 1)
		assert_eq(codes, [code])


## The engine closes with it when it stops. Godot takes the code for a mistake.
func test_ends_when_the_server_stops() -> void:
	await _open()
	var code_1012 := PackedByteArray([0x88, 0x02, 0x03, 0xF4])
	server.streams[0].put_data(code_1012)
	await _until(func() -> bool: return codes.size() == 1)
	assert_eq(codes, [1002])


func test_ends_without_a_code_when_the_connection_breaks() -> void:
	await _open()
	server.peers.clear()
	server.streams.clear()
	await _until(func() -> bool: return codes.size() == 1)
	assert_eq(codes, [LiveLine.NO_CODE])


func test_leaves_out_what_is_no_message() -> void:
	await _open()
	for text: String in ["", "hello", "[1]", "7", "null", '{"type": ', '{"type": "hello"}']:
		server.peers[0].send_text(text)
	server.peers[0].send(PackedByteArray([255, 254, 0]))
	server.peers[0].send_text('{"type": "resync"}')
	await _until(func() -> bool: return told.size() == 2)
	assert_eq(told, [{"type": "hello"}, {"type": "resync"}])


func test_takes_the_largest_message_that_the_engine_sends() -> void:
	await _open()
	server.peers[0].send_text(JSON.stringify({"type": "a", "data": "x".repeat(8000)}))
	await _until(func() -> bool: return told.size() == 1)
	assert_eq(told.size(), 1)


func test_close_tells_the_server_and_says_nothing_more() -> void:
	await _open()
	server.peers[0].send_text('{"type": "hello"}')
	line.close()
	await _until(server.are_all_closed)
	assert_true(server.are_all_closed())
	assert_eq(server.peers[0].get_close_code(), 1000)
	assert_eq([codes, told], [[], []])


func test_can_be_closed_by_what_it_tells() -> void:
	await _open()
	line.told.connect(func(_message: Dictionary) -> void: line.close())
	server.peers[0].send_text('{"type": "hello"}')
	server.peers[0].send_text('{"type": "resync"}')
	await _until(server.are_all_closed)
	await wait_seconds(0.1)
	assert_eq(told, [{"type": "hello"}])
	assert_eq(codes, [])


## A client that is gone holds none.
func test_a_line_that_nobody_holds_is_gone() -> void:
	await _open()
	var nodes := _count_nodes()
	line = null
	await _until(server.are_all_closed)
	assert_true(server.are_all_closed())
	assert_eq(_count_nodes(), nodes - 1)


func test_goes_on_while_the_game_is_paused() -> void:
	await _open()
	get_tree().paused = true
	server.process_mode = Node.PROCESS_MODE_ALWAYS
	server.peers[0].send_text('{"type": "hello"}')
	for frame: int in 60:
		await get_tree().process_frame
	get_tree().paused = false
	assert_eq(told.size(), 1)


## Nobody says so, and the engine's own signs of life can't be seen.
func test_notices_a_connection_that_is_dead() -> void:
	await _open()
	var opened := line as WebSocketLine
	assert_eq(opened._socket.heartbeat_interval, WebSocketLine.HEARTBEAT_SECONDS)
	opened._socket.heartbeat_interval = 0.2
	await wait_seconds(1)
	assert_eq(codes, [], "the server answers, so it goes on")
	assert_eq(server.received, 0, "and takes none of them for a message")

	server.process_mode = Node.PROCESS_MODE_DISABLED
	await _until(func() -> bool: return codes.size() == 1)
	assert_eq(codes, [LiveLine.NO_CODE])


func test_a_game_can_turn_it_off() -> void:
	var connection := FourXHttpConnection.new(server.url())
	assert_true(connection.has_live_updates)
	connection.has_live_updates = false
	assert_null(connection.listen(_request()))
	await wait_seconds(0.1)
	assert_eq(server.peers.size(), 0)


## An address of `https` leads to one of `wss`, so the token never goes over an open line.
func test_uses_the_scheme_of_the_server() -> void:
	var connection := FourXHttpConnection.new("https://localhost:1/game/")
	line = connection.listen(_request())
	var opened := line as WebSocketLine
	assert_eq(opened._socket.get_requested_url(), "wss://127.0.0.1:1/game/live?baseId=b")


## Requests take such an address, too.
func test_takes_a_scheme_in_capitals() -> void:
	_listen(server.url().replace("http", "HTTP"))
	await _until(server.has_open)
	assert_true(server.has_open())


func _open() -> void:
	_listen(server.url())
	await _until(func() -> bool: return server.has_open() and _is_open())


func _is_open() -> bool:
	var opened := line as WebSocketLine
	return opened._socket.get_ready_state() == WebSocketPeer.STATE_OPEN


func _listen(url: String) -> void:
	line = FourXHttpConnection.new(url).listen(_request())
	line.told.connect(func(message: Dictionary) -> void: told.append(message))
	line.ended.connect(func(code: int) -> void: codes.append(code))


func _request() -> Request:
	var request := Request.read("/live?baseId=b")
	request.token = SECRET
	request.app = FourXApp.new(FourXApp.ANDROID, "1.4.0")
	return request


func _start_refusing(status: String) -> TinyHttpServer:
	var refusing := TinyHttpServer.new()
	add_child_autofree(refusing)
	refusing.start()
	refusing.set_answer(status, "{}", ["Content-Type: application/json", "Retry-After: 5"])
	return refusing


## Nothing can keep Godot from logging a refusal. The token must not be in there.
func _expect_logged_refusal(status: String) -> void:
	assert_engine_error("Invalid status code. Got: '%s'" % status)
	assert_engine_error("Invalid response headers")
	for error: GutTrackedError in get_errors():
		var words: String = error.code + error.rationale
		assert_false(words.contains(SECRET))


## Only for a server that isn't there. Every other error still fails the test.
func _let_no_delay_warning_through() -> void:
	for error: GutTrackedError in get_errors():
		var is_warning: bool = error.error_type == Logger.ERROR_TYPE_WARNING
		if is_warning and error.contains_text(NO_DELAY_WARNING):
			error.handled = true


## As if Godot itself had logged it.
func _log(words: String, type: Logger.ErrorType) -> void:
	var tracker: GutErrorTracker = gut.error_tracker
	tracker.add_error("a_function", "a_file.cpp", 1, words, "", false, type, [])


func _unexpected_errors() -> int:
	return (
		get_errors().filter(func(error: GutTrackedError) -> bool: return not error.handled).size()
	)


func _host() -> String:
	return server.url().trim_prefix("http://")


func _count_nodes() -> int:
	return get_tree().root.get_child_count()


func _until(condition: Callable) -> void:
	await wait_until(condition, LONGEST_WAIT_SECONDS)
