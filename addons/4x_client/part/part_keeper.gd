extends RefCounted
## Everything that is the same for all parts: what they know of the server and keep true, their
## orders, and signing in and out. A part itself has only its rules and its words.

## There is something new to show.
signal changed
## The player has left, and nothing about them is known any more.
signal stopped
## An order of this part has been decided, or it got no answer. It comes before its result.
signal ordered
## There is a newer base, or something in it has ended. Unlike `changed`, a game doesn't hear this.
signal base_changed
## News of the base, for a part with `shows_base`.
signal march_arrived(march: FourXMarch)
signal march_gathered(march: FourXMarch)
signal march_returned(march: FourXMarch)

const Answer := preload("../connection/answer.gd")
const BaseKeeper := preload("../base/base_keeper.gd")
const BaseState := preload("../base/base_state.gd")
const Clock := preload("../time/clock.gd")
const Courier := preload("../connection/courier.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("kept_answer.gd")
const Reader := preload("../connection/reader.gd")
const Request := preload("../connection/request.gd")
const Stopwatch := preload("../time/stopwatch.gd")
const Uuid := preload("../shared/uuid.gd")

const NEVER_MS := 9_223_372_036_854_775_807
const MS_PER_SECOND := 1000.0

## Whether orders on the base, jobs that end there and what marches do make the part old, because
## the server counts them for it. What no order changes stays as it is, see `kept_answer.gd`.
var follows_base := false

## Whether the base itself has what the part shows. Then its news is the part's.
var shows_base := false

var _courier: Courier
var _clock: Clock
var _answers: Array[KeptAnswer] = []

## Null until signed in.
var _base: BaseKeeper


func _init(courier: Courier, clock: Clock) -> void:
	_courier = courier
	_clock = clock


## Adds an answer of the server that the part needs. A part can have several. See `kept_answer.gd`
## for what to give.
func keep(path: String, to_state: Callable) -> KeptAnswer:
	var answer := KeptAnswer.new(_courier, _clock, path, to_state)
	answer.changed.connect(changed.emit)
	_answers.append(answer)
	if _base:
		answer.start(_base)
	return answer


## Gives up an answer that isn't needed any more. A read that is under way ends without a word.
func let_go(answer: KeptAnswer) -> void:
	_answers.erase(answer)
	answer.stop()


## The base as it is now, or null while nobody is signed in.
func find_base() -> BaseState:
	return _base.state if _base else null


## The time on the server. Before signing in it means nothing.
func now_ms() -> int:
	return _base.now_ms() if _base else 0


## The time on the server when the ticks of the phone were at `ticks_ms`.
func ms_at(ticks_ms: int) -> int:
	return now_ms() - (_clock.ticks_ms() - ticks_ms)


## Begins with the player whose base `base` keeps.
func start(base: BaseKeeper) -> void:
	_base = base
	base.changed.connect(base_changed.emit)
	if follows_base:
		base.moved_on.connect(outdate_for_order)
	if shows_base:
		base.changed.connect(changed.emit)
		base.march_arrived.connect(march_arrived.emit)
		base.march_gathered.connect(march_gathered.emit)
		base.march_returned.connect(march_returned.emit)
	for answer: KeptAnswer in _answers:
		answer.start(base)


## Forgets everything about the player.
func stop() -> void:
	if _base:
		_base.changed.disconnect(base_changed.emit)
		if _base.moved_on.is_connected(outdate_for_order):
			_base.moved_on.disconnect(outdate_for_order)
	_base = null
	for answer: KeptAnswer in _answers:
		answer.stop()
	stopped.emit()


## Says that all the part knows may be old now. Whoever finds out can call it, as often as they
## like: it is read once, when somebody asks.
func outdate() -> void:
	for answer: KeptAnswer in _answers:
		answer.outdate()


## The same for an order of another part or news of the base, which leaves alone what no order
## changes.
func outdate_for_order() -> void:
	for answer: KeptAnswer in _answers:
		if answer.follows_orders:
			answer.outdate()


## The base goes by another pack from here on, and so does everything that is read from now on.
func change_pack() -> void:
	for answer: KeptAnswer in _answers.duplicate():
		answer.change_pack()


## Whether the player is in and the server has given every answer the part needs. It asks for those.
func is_known() -> bool:
	var unknown := _answers.filter(func(answer: KeptAnswer) -> bool: return answer.ask() == null)
	return _base != null and unknown.is_empty()


## Seconds until a moment on the server's clock: 0 when it is over, `INF` when it never comes.
func seconds_until(moment_ms: int) -> float:
	if moment_ms == NEVER_MS:
		return INF

	return maxi(0, moment_ms - _base.now_ms()) / MS_PER_SECOND if _base else 0.0


## Reads one of its answers again and waits for that, after something that changes it and is no
## order of this part. If the connection fails right then, it waits half a minute and no longer.
func renew(answer: KeptAnswer) -> void:
	answer.read_again()
	await _wait_until_read([answer.reader])


## Reads the base again, for a part that has seen that it can't be right any more.
func read_base_again() -> void:
	if _base:
		_base.read_again()


## Reads something once that isn't kept. `address` is a whole one, so it starts with a `/`. When
## nobody waits for it, `is_awaited` is false. Then a read that fails holds up no other one.
func look_up(address: String, is_awaited: bool = true) -> Answer:
	if not _base:
		return Answer.refusal(FourXResult.NOT_SIGNED_IN)

	var request := Request.read(address)
	request.is_awaited = is_awaited
	return await _courier.deliver(request)


## Gives an order: a POST to `path`, a PUT to put something in the place of what is there, a PATCH
## to change a part of that, or a DELETE to take it back. `path` is under the base, or a whole
## address when it starts with a `/`. `key` is empty for an order that the engine takes without one.
## When the server has decided, the part and the base are read again before this gives the server's
## answer. If the connection fails right then, it gives the answer after half a minute without them.
func give_order(
	path: String, body: Variant = null, method: String = Request.POST, key: String = Uuid.random()
) -> Answer:
	if not _base:
		return Answer.refusal(FourXResult.NOT_SIGNED_IN)

	var base := _base
	var address := path if path.begins_with("/") else "/bases/%s/%s" % [base.state.id, path]
	var request := Request.action(address, body, key, method)
	var answer := await _courier.deliver(request)
	# Another part may count it.
	base.moved_on.emit()
	ordered.emit()

	var readers: Array[Reader] = []
	for kept: KeptAnswer in _answers:
		if kept.follows_orders:
			kept.read_again()
			readers.append(kept.reader)
	base.read_again()
	readers.append(base.reader)
	if answer.is_final():
		await _wait_until_read(readers)
	return answer


## Gives an order that changes nothing but what its answer says, a POST to `path` under the base. So
## nothing is read again, and it gives the server's answer at once.
func send(path: String, body: Variant) -> Answer:
	if not _base:
		return Answer.refusal(FourXResult.NOT_SIGNED_IN)

	return await _courier.deliver(Request.action("/bases/%s/%s" % [_base.state.id, path], body))


## Finds out what is true after an order that may have run without an answer. The read of the base
## also shows whether the server still lets the player in.
func catch_up() -> void:
	outdate()
	if _base:
		_base.read_again()


## Gives an order whose answer says what the player got.
func claim(path: String, body: Variant = null) -> FourXClaim:
	var answer := await give_order(path, body)
	var claimed := FourXClaim.new()
	if not answer.is_ok():
		claimed.reason = answer.code()
		claimed.message = answer.message()
		return claimed

	var problems: Array[String] = []
	var given := JsonRecord.of(answer.body, "", problems)
	claimed.reward = FourXReward.of(given)
	claimed.vip_points = given.whole_number("vipPoints", 0)
	claimed.ok = problems.is_empty()
	if not claimed.ok:
		claimed.reason = FourXResult.ANSWER_UNREADABLE
		claimed.message = problems[0]
	return claimed


## Gives an order whose answer is the base: a POST to `path` under it, or another method. `body` can
## be a callable, see `Request`.
func give_order_on_base(
	path: String, body: Variant = {}, method: String = Request.POST
) -> FourXResult:
	if not _base:
		return FourXResult.refusal(FourXResult.NOT_SIGNED_IN)

	return await _base.give_order(path, body, null, method)


## Waits until all of `readers` have read, but no longer than for an answer.
func _wait_until_read(readers: Array[Reader]) -> void:
	for reader: Reader in readers:
		reader.is_awaited = true

	var waiting := Stopwatch.new(_clock)
	for reader: Reader in readers:
		await reader.wait_until_read(maxf(0.0, Courier.PATIENCE_SECONDS - waiting.seconds()))

	for reader: Reader in readers:
		reader.is_awaited = false
