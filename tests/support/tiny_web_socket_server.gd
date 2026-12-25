extends Node
## A server on this computer for lines of live updates. It lets everybody in, and says what a test
## wants.

const LOCALHOST := "127.0.0.1"

## Everybody who came, oldest first.
var peers: Array[WebSocketPeer] = []
## Their connections, for what Godot's WebSocket doesn't send.
var streams: Array[StreamPeerTCP] = []
## How many messages came in. The client has nothing to say.
var received := 0

var _server := TCPServer.new()


func start() -> void:
	# Port 0 lets the system pick a free one.
	var error := _server.listen(0, LOCALHOST)
	assert(error == OK, error_string(error))


func url() -> String:
	return "http://%s:%d" % [LOCALHOST, _server.get_local_port()]


func has_open() -> bool:
	return peers.any(_is_in_state.bind(WebSocketPeer.STATE_OPEN))


func are_all_closed() -> bool:
	return peers.all(_is_in_state.bind(WebSocketPeer.STATE_CLOSED))


func _is_in_state(peer: WebSocketPeer, state: WebSocketPeer.State) -> bool:
	return peer.get_ready_state() == state


func _process(_delta: float) -> void:
	if _server.is_connection_available():
		var peer := WebSocketPeer.new()
		streams.append(_server.take_connection())
		peer.accept_stream(streams[-1])
		peers.append(peer)

	for peer: WebSocketPeer in peers:
		peer.poll()
		received += peer.get_available_packet_count()
		while peer.get_available_packet_count() > 0:
			peer.get_packet()
