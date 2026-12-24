extends Node
## A web server on this computer that gives the one answer a test puts in.

const LOCALHOST := "127.0.0.1"

## The answer up to its body, as it goes over the line. While empty, nobody gets one.
var answer := ""
## What came in, as it came over the line.
var received: PackedStringArray = []

var _body := PackedByteArray()
var _server := TCPServer.new()
var _peers: Array[StreamPeerTCP] = []


func start() -> void:
	# Port 0 lets the system pick a free one.
	var error := _server.listen(0, LOCALHOST)
	assert(error == OK, error_string(error))


func url() -> String:
	return "http://%s:%d" % [LOCALHOST, _server.get_local_port()]


func set_answer(status: String, body: String, headers: PackedStringArray = []) -> void:
	set_answer_in_bytes(status, body.to_utf8_buffer(), headers)


## The same, for a body that isn't text.
func set_answer_in_bytes(status: String, body: PackedByteArray, headers: PackedStringArray) -> void:
	var lines := PackedStringArray(["HTTP/1.1 " + status, "Connection: close"])
	lines.append("Content-Length: %d" % body.size())
	lines.append_array(headers)
	answer = "\r\n".join(lines) + "\r\n\r\n"
	_body = body


func _process(_delta: float) -> void:
	if _server.is_connection_available():
		_peers.append(_server.take_connection())

	for peer: StreamPeerTCP in _peers.duplicate():
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_peers.erase(peer)
		elif peer.get_available_bytes() > 0:
			received.append(peer.get_utf8_string(peer.get_available_bytes()))
			if answer:
				peer.put_data(answer.to_utf8_buffer() + _body)
				peer.disconnect_from_host()
				_peers.erase(peer)
