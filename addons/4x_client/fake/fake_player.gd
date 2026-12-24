extends RefCounted
## One player of the fake server, with everything the server keeps for them. What belongs to a
## player goes here, so that nobody gets at what is another's.
##
## It is one account. After that was deleted, the same phone is another player.

const Answer := preload("../connection/answer.gd")
const FakeBase := preload("fake_base.gd")
const FakeDrops := preload("fake_drops.gd")
const FakeEvents := preload("fake_events.gd")
const FakeReports := preload("fake_reports.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")
const Uuid := preload("../shared/uuid.gd")

const BAD_REQUEST := 400
const NOT_FOUND := 404
const CONFLICT := 409

const NEVER_MS := 9_223_372_036_854_775_807

var account_id := Uuid.random()
## When the account may be deleted, or `NEVER_MS` while nobody has asked for it.
var deletes_ms := NEVER_MS
## As it was saved last. What happened since then only counts for the player.
var base: FakeBase:
	set(value):
		base = value
		if is_founded:
			_events.save(base)
## Whether the player has founded `base`. Until then only the calls of `FourXFakeServer` get at it.
var is_founded := false
## The keys of everything of theirs that has run. Like on the engine, the same key from another
## player is another order.
var done_keys: Array[String] = []
## What was answered to those that don't show the base, by their key.
var results: Dictionary[String, Dictionary] = {}
## What came out of items that give something by chance, by the key of the order. It is shown beside
## the base, also when the order is sent again.
var openings: Dictionary[String, Dictionary] = {}
## The entries that their next rolls give, by the item that rolls.
var next_rolls: Dictionary[String, Array] = {}
## The code their next order is refused with, or empty.
var next_refusal := ""

var _events: FakeEvents


func _init(pack: Pack, events: FakeEvents) -> void:
	_events = events
	base = FakeBase.prepared(pack, events)


## Lets a roll of theirs give this entry, after those that are decided already.
func decide_next_roll(item_id: String, entry_id: String) -> void:
	var waiting: Array = next_rolls.get(item_id, [])
	next_rolls[item_id] = waiting + [entry_id]


## Uses an item that gives something by chance. `settled` gets what came up.
func open_drop(
	drops: FakeDrops, settled: FakeBase, item_id: String, count: int, key: String
) -> void:
	var waiting: Array = next_rolls.get(item_id, [])
	var decided: Array[String] = []
	decided.assign(waiting.slice(0, count))
	next_rolls[item_id] = waiting.slice(count)
	openings[key] = {"opened": drops.open(settled, item_id, count, decided)}


## What the engine shows beside the base in the answer to the order with this key.
func opened_with(key: String) -> Dictionary:
	return openings.get(key, {})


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


## Claims a tier of the event that `request` names. Null when `settled` has its reward.
func claim_event(events: FakeEvents, settled: FakeBase, request: Request, now_ms: int) -> Answer:
	var event_id := request.path.get_slice("/", 4).uri_decode()
	var tier: int = request.body.tier
	var problem := events.problem(settled, event_id, tier, now_ms)
	if problem:
		var statuses := {
			"BAD_REQUEST": BAD_REQUEST, "UNKNOWN_TIER": BAD_REQUEST, "UNKNOWN_EVENT": NOT_FOUND
		}
		var status: int = statuses.get(problem, CONFLICT)
		var refusal := {"error": problem, "message": "refused for tier %d of an event" % tier}
		return Answer.of(status, JSON.stringify(refusal))

	results[request.key] = events.claim(settled, event_id, tier)
	return null
