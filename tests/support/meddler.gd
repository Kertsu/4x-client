extends FourXConnection
## Stands before a server and changes what it answers.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

## `func(request: Request, answer: Answer) -> Answer`. It comes once the server has answered, and
## can wait.
var meddle: Callable

var _server: FourXConnection


func _init(server: FourXConnection) -> void:
	_server = server
	server.doorbell_rang.connect(doorbell_rang.emit)


func address() -> String:
	return _server.address()


func listen(request: Request) -> LiveLine:
	return _server.listen(request)


func send(request: Request) -> Answer:
	var answer: Answer = await _server.send(request)
	return await meddle.call(request, answer) if meddle else answer
