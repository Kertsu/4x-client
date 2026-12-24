extends FourXConnection
## A connection on which a test gives every answer itself, when it wants to.

## Every request that was sent, oldest first. The same one sent twice is here twice.
var sent: Array[Request] = []

var _pending: Array[Pending] = []


class Pending:
	extends RefCounted
	signal answered(with: Answer)


func address() -> String:
	return "scripted"


func send(request: Request) -> Answer:
	sent.append(request)
	var pending := Pending.new()
	_pending.append(pending)
	return await pending.answered


## How many requests are out at this moment.
func pending_count() -> int:
	return _pending.size()


func answer(status: int, body: Dictionary = {}, retry_after: String = "") -> void:
	answer_text(status, JSON.stringify(body), retry_after)


func answer_text(status: int, text: String, retry_after: String = "") -> void:
	answer_with(Answer.of(status, text, retry_after))


func answer_with(whole_answer: Answer) -> void:
	var pending: Pending = _pending.pop_front()
	pending.answered.emit(whole_answer)


func answer_nothing() -> void:
	var pending: Pending = _pending.pop_front()
	pending.answered.emit(Answer.none())
