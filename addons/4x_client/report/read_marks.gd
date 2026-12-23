extends RefCounted
## Which reports the player has read: what the server says, and what is on its way to it.
##
## A mark counts from the moment it is made, whatever a read brings that left before it. It goes
## when an answer is in that knows it, or when the server didn't take it. Then the server's word is
## right.

## A report counts as read, or not any more, before the server's next answer says so.
signal changed

const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const ReportList := preload("report_list.gd")

const PATH := "reports/read"

## As long as the client tries an order.
const PATIENCE_MS := 30_000

var _keeper: PartKeeper
var _kept: KeptAnswer
## Those that the inbox doesn't know yet, oldest first.
var _marks: Array[Mark] = []


## Some reports that are marked with one order.
class Mark:
	extends RefCounted
	signal ended

	var report_ids: Array[String]
	## Null until the order has ended.
	var result: FourXResult
	## Whether the server has answered it.
	var is_decided := false

	static func done() -> Mark:
		var made := Mark.new()
		made.result = FourXResult.success()
		made.is_decided = true
		return made


func _init(keeper: PartKeeper, kept: KeptAnswer) -> void:
	_keeper = keeper
	_kept = kept
	kept.taken.connect(_drop_known.unbind(1))
	keeper.stopped.connect(_forget)


func is_read(report: FourXReport) -> bool:
	return report.is_read or _find_mark(report.id) != null


## Those that the player hasn't read, by what is known now.
func unread_ids() -> Array[String]:
	var list: ReportList = _kept.find_state()
	var unread: Array[String] = list.unread_ids() if list else ([] as Array[String])
	return unread.filter(func(id: String) -> bool: return _find_mark(id) == null)


## Marks these reports, also one that isn't in the inbox yet. What is read already isn't sent again.
## When all the others are on their way, this waits for those. If one of them gets no answer in its
## time, and this call hasn't waited as long as for an order of its own, it sends them all itself.
func mark(report_ids: Array[String]) -> FourXResult:
	var base := _keeper.find_base()
	if not base:
		return FourXResult.refusal(FourXResult.NOT_SIGNED_IN)

	var own_id := base.id
	var begun_ms := _keeper.now_ms()
	var unread := _unread_among(report_ids)
	while not _is_any_new(unread):
		var ended := await _wait_for(_marks_of(unread))
		base = _keeper.find_base()
		var is_same_player := base != null and base.id == own_id
		var is_over := _keeper.now_ms() - begun_ms >= PATIENCE_MS
		if ended.is_decided or is_over or not is_same_player:
			return ended.result
		unread = _unread_among(report_ids)

	var sent := await _send(unread)
	return sent.result


## Gives the first one without an answer, as soon as there is one. Otherwise the first that was
## refused, or one that worked.
func _wait_for(under_way: Array[Mark]) -> Mark:
	var refused: Mark = null
	for earlier: Mark in under_way:
		if not earlier.result:
			await earlier.ended
		if not earlier.is_decided:
			return earlier
		if not earlier.result.ok and not refused:
			refused = earlier
	return refused if refused else Mark.done()


func _send(report_ids: Array[String]) -> Mark:
	var sent := Mark.new()
	sent.report_ids = report_ids
	_marks.append(sent)
	changed.emit()

	var answer := await _keeper.give_order(PATH, {"ids": report_ids})

	sent.is_decided = answer.is_final()
	sent.result = FourXResult.success()
	if not answer.is_ok():
		sent.result = FourXResult.refusal(answer.code(), answer.message())
	if not answer.is_ok() or not _is_inbox_older(sent):
		_marks.erase(sent)
		if not answer.is_ok():
			changed.emit()
	sent.ended.emit()
	return sent


## Whether the inbox was read before the server took the mark. That is so when the connection failed
## right after it.
func _is_inbox_older(taken: Mark) -> bool:
	var list: ReportList = _kept.find_state()
	return list.unread_ids().any(taken.report_ids.has) if list else false


## One request is on its way at a time, so an answer that comes after the server took a mark knows
## it.
func _drop_known() -> void:
	for each: Mark in _marks.duplicate():
		if each.result:
			_marks.erase(each)


## Those of these ids that the inbox doesn't have as read.
func _unread_among(report_ids: Array[String]) -> Array[String]:
	var list: ReportList = _kept.find_state()
	var read_ids: Array[String] = list.read_ids() if list else ([] as Array[String])
	return report_ids.filter(func(id: String) -> bool: return id not in read_ids)


## Not in a function that waits: the lambda holds this object, and would keep it after the client is
## gone.
func _is_any_new(report_ids: Array[String]) -> bool:
	return report_ids.any(func(id: String) -> bool: return _find_mark(id) == null)


## The marks that have one of these ids, the oldest first.
func _marks_of(report_ids: Array[String]) -> Array[Mark]:
	return _marks.filter(func(each: Mark) -> bool: return each.report_ids.any(report_ids.has))


func _find_mark(report_id: String) -> Mark:
	for each: Mark in _marks:
		if report_id in each.report_ids:
			return each

	return null


## The next player can have reports with the same ids.
func _forget() -> void:
	_marks.clear()
