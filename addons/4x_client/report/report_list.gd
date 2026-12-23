extends "../part/part_state.gd"
## The inbox as one answer of the server describes it.

const JsonRecord := preload("../shared/json_record.gd")
const ReportList := preload("report_list.gd")
const ReportReader := preload("report_reader.gd")

## Nothing tells when somebody else does something to the base, or when the server pays for an
## event. So a screen that stays open asks again after this time.
const LONGEST_MS := 60_000

## In the server's order: the newest first, and those of one moment by their ids.
var reports: Array[FourXReport] = []


## `at_ms` is when the server said so. `next_payment` gives the first moment after another at which
## the server may pay for quests by itself, `func(after_ms: int) -> int`. It files a report then.
static func of(answer: JsonRecord, at_ms: int, next_payment: Callable) -> ReportList:
	var list := ReportList.new()
	var next_payment_ms: int = next_payment.call(at_ms)
	list.old_from_ms = mini(at_ms + LONGEST_MS, next_payment_ms)
	for entry: JsonRecord in answer.records("reports"):
		list.reports.append(ReportReader.read(entry))
	return list


func ids() -> Array[String]:
	return _ids_where(func(_report: FourXReport) -> bool: return true)


func read_ids() -> Array[String]:
	return _ids_where(func(report: FourXReport) -> bool: return report.is_read)


func unread_ids() -> Array[String]:
	return _ids_where(func(report: FourXReport) -> bool: return not report.is_read)


func _ids_where(is_wanted: Callable) -> Array[String]:
	var found: Array[String] = []
	for report: FourXReport in reports.filter(is_wanted):
		found.append(report.id)
	return found
