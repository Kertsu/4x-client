extends RefCounted
## The inbox of a base on the fake server, by the engine's rules.

const FakeReports := preload("fake_reports.gd")
const IsoTime := preload("../shared/iso_time.gd")

## The inbox shows so many, the newest ones.
const MOST_SHOWN := 50
## One request marks so many, at most.
const MOST_MARKED := 100

## By id. A report never changes.
var _filed: Dictionary[String, Report] = {}
## The ids of those the player has read.
var _read_ids: Array[String] = []
## How often each offer was bought, for good.
var _purchases: Dictionary[String, int] = {}


class Report:
	extends RefCounted
	var id: String
	var kind: String
	var at_ms: int
	var payload: Dictionary


func copy() -> FakeReports:
	var made := FakeReports.new()
	made._filed = _filed.duplicate()
	made._read_ids = _read_ids.duplicate()
	made._purchases = _purchases.duplicate()
	return made


## How many were filed so far, also those the inbox doesn't show any more.
func count() -> int:
	return _filed.size()


## `payload` is what the engine writes about it. Filing an id again changes nothing.
func file(id: String, kind: String, at_ms: int, payload: Dictionary) -> void:
	if id in _filed:
		return

	var report := Report.new()
	report.id = id
	report.kind = kind
	report.at_ms = at_ms
	report.payload = payload
	_filed[id] = report


## The id has how often the offer was bought for good, so every purchase has a report.
func file_purchase(offer_id: String, at_ms: int, payload: Dictionary) -> void:
	_purchases[offer_id] = _purchases.get(offer_id, 0) + 1
	file("purchase:%s:%d" % [offer_id, _purchases[offer_id]], "store.purchased", at_ms, payload)


## Whether the engine takes these ids in one request.
static func can_mark(ids: Array) -> bool:
	return ids.size() <= MOST_MARKED and "" not in ids


## Ignores ids that no report has.
func mark_read(ids: Array) -> void:
	for id: String in ids:
		if id in _filed and id not in _read_ids:
			_read_ids.append(id)


## The engine's answer about the inbox, with the fields this client reads.
func to_view() -> Dictionary:
	var newest_first := _filed.values()
	newest_first.sort_custom(
		func(left: Report, right: Report) -> bool:
			return left.id > right.id if left.at_ms == right.at_ms else left.at_ms > right.at_ms
	)
	return {"reports": newest_first.slice(0, MOST_SHOWN).map(_report_to_view)}


func _report_to_view(report: Report) -> Dictionary:
	return {
		"id": report.id,
		"type": report.kind,
		"at": IsoTime.from_unix_ms(report.at_ms),
		"payload": report.payload,
		"read": report.id in _read_ids,
	}
