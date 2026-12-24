extends RefCounted
## One request to the engine.

const Request := preload("request.gd")
const Uuid := preload("../shared/uuid.gd")

const GET := "GET"
const POST := "POST"
const PUT := "PUT"
const PATCH := "PATCH"
const DELETE := "DELETE"

var method: String
var path: String
## Null for a request without one. A callable gives it when the request leaves for the first time,
## for an order that has to know what the server answered to those before it.
var body: Variant
## For a `body` that is a callable: whether it can be written yet, so `func() -> bool`. While it
## can't, the order waits and everything else goes past it.
var can_write_body: Callable
## Lets the server see that a request sent again is the same one, so that it runs only once. Empty
## for a request that needs none.
var key: String
## Who is asking. The courier fills it in.
var token: String
## Which app is asking. The courier fills it in. Null for one that doesn't say.
var app: FourXApp
## Whether an order gives its result only after this read.
var is_awaited := false
## Whether this asks for the server's pack, so that the answer of any server counts.
var is_about_pack := false
## Whether the server takes this from any app, however old.
var is_for_any_app := false
## Whether this read has to know what was there before the next order. Then it leaves before that,
## unless this read is the only one that fails.
var goes_first := false


## Asks for something and changes nothing.
static func read(read_path: String) -> Request:
	var request := Request.new()
	request.method = GET
	request.path = read_path
	return request


## Changes something. Every action has a key of its own, also when it looks like one before it.
static func action(
	action_path: String,
	action_body: Variant = null,
	action_key: String = Uuid.random(),
	action_method: String = POST
) -> Request:
	var request := Request.new()
	request.method = action_method
	request.path = action_path
	request.body = action_body
	request.key = action_key
	return request


## Settles what the body is, before it is sent. Sent again, it is the same one.
func write_body() -> void:
	if body is Callable:
		var write: Callable = body
		body = write.call()


func is_held_up() -> bool:
	return body is Callable and can_write_body.is_valid() and not can_write_body.call()


func is_action() -> bool:
	return method != GET
