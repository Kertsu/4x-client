class_name FourXReports
extends FourXPart
## The inbox: what happened to the base, also while the player was away. It is
## [member FourXClient.reports].
##
## The server writes the reports. This part reads them again when somebody asks after an order,
## after a march came home, and once a new day or week of the game has started. Nothing tells about
## what others do, so while somebody asks, they are also read once a minute.
##
## A game that never asks for reports hears of none, and nothing is sent. So for a red dot on the
## main screen, ask [method unread_count] there, a few times a second like everything else.

## There is a new report. It comes once for each, the oldest first, and after
## [signal FourXPart.changed]. The client only finds one when it reads the inbox, so something has
## to ask for reports. What is there already at the first look after [method FourXClient.sign_in]
## isn't told: [method unread_count] has it. A report can be older than others that are there
## already, and [member FourXReport.is_read] is true for one that was marked before it came.
signal arrived(report: FourXReport)

const KeptAnswer := preload("../part/kept_answer.gd")
const ReadMarks := preload("read_marks.gd")
const ReportList := preload("report_list.gd")

const PATH := "reports"

var _kept: KeptAnswer
var _marks: ReadMarks
## The last inbox whose reports were told or needn't be. Null until the first one.
var _told: ReportList


## [param next_payment] says when the server pays something by itself. See `report_list.gd`.
func _init(keeper: PartKeeper, next_payment: Callable) -> void:
	super(keeper)
	keeper.follows_base = true
	_kept = keeper.keep(PATH, ReportList.of.bind(next_payment))
	_kept.follows_pack = false
	_kept.changed.connect(_tell_new)
	_marks = ReadMarks.new(keeper, _kept)
	_marks.changed.connect(changed.emit)
	keeper.stopped.connect(_forget_told)


## The newest 50 reports, the newest first. The server doesn't show older ones any more.
func all() -> Array[FourXReport]:
	var found: Array[FourXReport] = []
	for report: FourXReport in _known():
		found.append(_show(report))
	return found


## The report with this [member FourXReport.id]. Null when it isn't among [method all]. That of a
## march has the [member FourXMarch.id].
func find(report_id: String) -> FourXReport:
	for report: FourXReport in _known():
		if report.id == report_id:
			return _show(report)

	return null


## How many of [method all] the player hasn't read. So it is 50 at most, also when more happened.
func unread_count() -> int:
	_kept.ask()
	return _marks.unread_ids().size()


## Marks the report with this [member FourXReport.id] as read. That shows at once, before the
## server has answered. When it is refused or gets no answer, what the server says counts again.
##
## It also works for a march that has just come home, by its [member FourXMarch.id], before the
## report is among [method all]. A report that is read already, or that the server doesn't have any
## more, is a success too.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]BAD_REQUEST[/code]: the id is empty.
func mark_read(report_id: String) -> FourXResult:
	return await _marks.mark([report_id])


## Marks every report that is among [method all] now as read, like [method mark_read]. One that the
## client hasn't read from the server yet stays unread, so the player doesn't miss it.
func mark_all_read() -> FourXResult:
	var list: ReportList = _kept.find_state()
	return await _marks.mark(list.unread_ids() if list else ([] as Array[String]))


func _known() -> Array[FourXReport]:
	var list: ReportList = _kept.ask()
	return list.reports if list else ([] as Array[FourXReport])


func _show(report: FourXReport) -> FourXReport:
	var seen := report.seen_by(_keeper.find_base().id)
	seen.is_read = _marks.is_read(report)
	return seen


## The server can file a report late, with an older moment. So a new one is one with a new id,
## wherever it is.
func _tell_new() -> void:
	var list: ReportList = _kept.find_state()
	var before := _told
	_told = list
	if not before:
		return

	var ids_before := before.ids()
	var own_id := _keeper.find_base().id
	var oldest_first := list.reports.duplicate()
	oldest_first.reverse()
	for report: FourXReport in oldest_first:
		var base := _keeper.find_base()
		if not base or base.id != own_id:
			return
		if report.id not in ids_before:
			arrived.emit(_show(report))


func _forget_told() -> void:
	_told = null
