extends "live_line.gd"
## A line to a real 4x-engine server.
##
## Godot's WebSocket only works when it is asked again and again. A node does that in every frame.
## It doesn't hold the line, so a line that nobody holds any more is gone with its connection.
##
## Godot leaves some things out. It has no code for a line that was refused, it makes 1002 of the
## codes 1012 and 1013, and it forgets messages that came together with the end.

const WebSocketLine := preload("web_socket_line.gd")

## A phone's connection can die without a word. So the line asks the server for a sign of life this
## often, and is lost when there was none until the next time. The engine does the same from its
## side, but Godot doesn't tell of that. It is no shorter because every sign wakes the phone's
## radio.
const HEARTBEAT_SECONDS := 30.0

## Below zero, Godot has no code to tell.
const FIRST_CODE := 0

var _socket := WebSocketPeer.new()
var _is_over := false


class Poller:
	extends Node
	var line: WeakRef

	func _process(_delta: float) -> void:
		var polled: WebSocketLine = line.get_ref()
		if not polled or not polled.poll():
			queue_free()


## `url` starts with `ws://` or `wss://`. The player's token is in `headers` and never in `url`,
## which others can log.
func _init(url: String, headers: PackedStringArray) -> void:
	_socket.handshake_headers = headers
	_socket.heartbeat_interval = HEARTBEAT_SECONDS
	# When this fails, the socket is closed, and the first poll says so.
	_socket.connect_to_url(url)

	var poller := Poller.new()
	poller.line = weakref(self)
	poller.process_mode = Node.PROCESS_MODE_ALWAYS
	var tree: SceneTree = Engine.get_main_loop()
	# Deferred, because the root can't take a child while a scene is being set up.
	tree.root.add_child.call_deferred(poller)


func close() -> void:
	if _is_over:
		return

	_is_over = true
	_socket.close()
	# The server hears of it now, because nobody polls any more.
	_socket.poll()


## Tells what has come in. False once there is nothing more to come.
func poll() -> bool:
	if _is_over:
		return false

	_socket.poll()
	while not _is_over and _socket.get_available_packet_count() > 0:
		var json := JSON.new()
		if (
			json.parse(_socket.get_packet().get_string_from_utf8()) == OK
			and json.data is Dictionary
		):
			var message: Dictionary = json.data
			told.emit(message)
	if not _is_over and _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_is_over = true
		var code := _socket.get_close_code()
		ended.emit(code if code >= FIRST_CODE else NO_CODE)
	return not _is_over
