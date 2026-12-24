extends RefCounted
## What came back for a request that was sent once.

const Answer := preload("answer.gd")

## The status when nothing came back in time.
const NO_STATUS := 0

## Done, with nothing to say about it.
const NO_CONTENT := 204
const FIRST_REFUSAL := 400
const UNAUTHORIZED := 401
const BUSY := 503
const TOO_MANY_REQUESTS := 429
const FIRST_SERVER_ERROR := 500

## What an engine says from the moment on at which it knows that another one has a newer pack.
const PACK_OUTDATED := "PACK_OUTDATED"
const OUTDATED_RETRY_AFTER := "1"
## The same for one that isn't in charge yet.
const SERVER_STARTING := "SERVER_STARTING"

## The app is too old for the server's pack.
const UPGRADE_REQUIRED := 426
const CLIENT_UPDATE_REQUIRED := "CLIENT_UPDATE_REQUIRED"

## Where `body` has an answer that is a list and no object.
const LIST := "list"

## The HTTP status, or `NO_STATUS`.
var status := NO_STATUS
## The answer's JSON object. A list is in it as `LIST`. Empty for anything else, such as a page of a
## proxy.
var body: Dictionary = {}
## The answer as it came, for a file whose hash is known. Empty when the connection leaves it out.
var bytes := PackedByteArray()
## The hash of the pack that the server plays by, as it names it with its answers. Empty for an
## answer that says nothing about that, such as a file that a cache can have kept, or a page of a
## proxy.
var pack_hash := ""
## How long the server asks to wait before sending again, or 0.
var retry_after_seconds := 0.0

## When the request left and the answer came in, in ticks of the clock.
var sent_ticks_ms: int
var received_ticks_ms: int


static func none() -> Answer:
	return Answer.new()


static func of(http_status: int, text: String, retry_after: String = "") -> Answer:
	var json := JSON.new()
	var is_json := json.parse(text) == OK and (json.data is Dictionary or json.data is Array)

	var answer := Answer.new()
	# The engine answers in JSON, or says that there is nothing to say. Anything else comes from
	# something in between, such as a hotel's sign-in page, and decides nothing.
	if http_status >= FIRST_SERVER_ERROR or http_status == NO_CONTENT or is_json:
		answer.status = http_status
		answer.retry_after_seconds = retry_after.to_float()
	if is_json:
		answer.body = json.data if json.data is Dictionary else {LIST: json.data}
	return answer


## In place of an answer that is there, but lacks what was asked for.
static func unreadable(problem: String) -> Answer:
	var content := {"error": FourXResult.ANSWER_UNREADABLE, "message": problem}
	return Answer.of(FIRST_SERVER_ERROR, JSON.stringify(content))


## In place of an answer of a server with an older pack, what the engine says once it has noticed.
static func outdated() -> Answer:
	return Answer.of(BUSY, JSON.stringify({"error": PACK_OUTDATED}), OUTDATED_RETRY_AFTER)


## In place of an answer, for something that can't even be sent.
static func refusal(code_of_it: String) -> Answer:
	return Answer.of(FIRST_REFUSAL, JSON.stringify({"error": code_of_it}))


func is_ok() -> bool:
	return status >= 200 and status < 300


## Whether the server has decided. If not, the same request is sent again.
func is_final() -> bool:
	if status == TOO_MANY_REQUESTS:
		return retry_after_seconds == 0.0

	return status != NO_STATUS and status < FIRST_SERVER_ERROR


## Whether the server takes no app as old as this one. A proxy can use the same status for something
## else.
func is_for_old_app() -> bool:
	return status == UPGRADE_REQUIRED and code() == CLIENT_UPDATE_REQUIRED


## The engine's code for a refusal, such as `QUEUE_BUSY`.
func code() -> String:
	if status == NO_STATUS:
		return FourXResult.NO_ANSWER

	# The engine's codes are in capitals. For an unknown address it says "Not Found" instead.
	var error := str(body.get("error", ""))
	return error if error and error == error.to_upper() else "HTTP_%d" % status


## The server's own words about it, for a log. They aren't meant for players.
func message() -> String:
	return str(body.get("message", ""))
