extends FourXConnection
## A server that knows its players and has lost all of their bases.

var _server: FourXConnection


func _init(server: FourXConnection) -> void:
	_server = server


func address() -> String:
	return _server.address()


func listen(request: Request) -> LiveLine:
	return _server.listen(request)


func send(request: Request) -> Answer:
	if request.path.begins_with("/bases/"):
		return Answer.of(404, JSON.stringify({"error": "NOT_FOUND"}))
	return await _server.send(request)
