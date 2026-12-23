extends RefCounted
## One player of the fake server, with everything the server keeps for them. What belongs to a
## player goes here, so that nobody gets at what is another's.
##
## It is one account. After that was deleted, the same phone is another player.

const FakeBase := preload("fake_base.gd")
const FakeEvents := preload("fake_events.gd")
const FakeReports := preload("fake_reports.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")
const Uuid := preload("../shared/uuid.gd")

const NEVER_MS := 9_223_372_036_854_775_807

var account_id := Uuid.random()
## When the account may be deleted, or `NEVER_MS` while nobody has asked for it.
var deletes_ms := NEVER_MS
var base: FakeBase
## Whether the player has founded `base`. Until then only the calls of `FourXFakeServer` get at it.
var is_founded := false
## The keys of everything of theirs that has run. Like on the engine, the same key from another
## player is another order.
var done_keys: Array[String] = []
## What was answered to those that don't show the base, by their key.
var results: Dictionary[String, Dictionary] = {}
## The code their next order is refused with, or empty.
var next_refusal := ""


func _init(pack: Pack, events: FakeEvents) -> void:
	base = FakeBase.prepared(pack, events)


## The engine's answer about the inbox, with everything up to now in it. `settled` is the base as it
## is now. The engine only saves that here when there is a new report.
func open_inbox(settled: FakeBase) -> Dictionary:
	if settled.reports.count() > base.reports.count():
		base = settled
	return base.reports.to_view()


## Marks the reports that `request` names, also one that is filed only now. False when the engine
## refuses it.
func mark_reports_read(settled: FakeBase, request: Request) -> bool:
	var ids: Array = request.body.ids
	if not FakeReports.can_mark(ids):
		return false

	open_inbox(settled)
	base.reports.mark_read(ids)
	results[request.key] = base.reports.to_view()
	return true
