extends RefCounted
## What the server last said about the events, for the part and for the base: when an event closes,
## the server pays into the base what was reached in it and not claimed.

const EventList := preload("event_list.gd")
const EventWindow := preload("event_window.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")

const PATH := "events"

var _keeper: PartKeeper
var _kept: KeptAnswer
## Those of the last answer.
var _windows: Array[EventWindow] = []
## When others closed that the server doesn't list any more, for as long as the base in hand may
## lack what they paid.
var _closed_ms: Array[int] = []


func _init(keeper: PartKeeper) -> void:
	_keeper = keeper
	keeper.follows_base = true
	_kept = keeper.keep(PATH, EventList.of)
	_kept.taken.connect(_learn)
	keeper.stopped.connect(_forget)


## Null until the server has said it.
func find_list() -> EventList:
	var list: EventList = _kept.ask()
	return list


## The first moment after `after_ms` at which the server pays for an event. Far away when nothing
## waits in one. This reads nothing: a game that never asked for events has none here.
func next_payment_ms(after_ms: int) -> int:
	# Something that happened since the answer can have reached one more tier.
	var may_have_scored := _kept.is_outdated()
	var next := PartKeeper.NEVER_MS
	for window: EventWindow in _windows:
		if window.closes_ms > after_ms and window.may_pay(may_have_scored):
			next = mini(next, window.closes_ms)
	for closed_ms: int in _closed_ms:
		if closed_ms > after_ms:
			next = mini(next, closed_ms)
	return next


func _learn(newer: EventList) -> void:
	var listed := newer.windows.map(func(window: EventWindow) -> String: return window.id)
	# An answer without an event doesn't say any more what the player had in it at the end.
	var may_have_scored := _kept.is_outdated()
	for window: EventWindow in _windows:
		if window.id not in listed and window.may_pay(may_have_scored):
			_closed_ms.append(window.closes_ms)

	var known_ms := _keeper.find_base().as_of_ms
	_closed_ms = _closed_ms.filter(func(closed_ms: int) -> bool: return closed_ms > known_ms)
	_windows = newer.windows


func _forget() -> void:
	_windows = []
	_closed_ms = []
