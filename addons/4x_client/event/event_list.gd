extends "../part/part_state.gd"
## All events as one answer of the server describes them. It has everything about them, so what the
## game's own pack says doesn't matter here, and the two can differ after an update.

const BaseState := preload("../base/base_state.gd")
const EventList := preload("event_list.gd")
const EventWindow := preload("event_window.gd")
const JsonRecord := preload("../shared/json_record.gd")

## Nothing tells when an operator adds an event, so a screen that stays open asks again after this
## time. What the player does makes the list old before that.
const LONGEST_MS := 60_000

## In the order they begin.
var windows: Array[EventWindow] = []


## `at_ms` is when the server said so.
static func of(answer: JsonRecord, at_ms: int) -> EventList:
	var list := EventList.new()
	list.old_from_ms = at_ms + LONGEST_MS
	for entry: JsonRecord in answer.records("events"):
		list.windows.append(EventWindow.new(entry))
	return list


## The events that aren't closed at `now_ms`, for `base` as it is then.
func events_at(base: BaseState, now_ms: int) -> Array[FourXEvent]:
	var events: Array[FourXEvent] = []
	for window: EventWindow in windows:
		if now_ms < window.closes_ms:
			events.append(window.to_event(base, now_ms))
	return events


## How many rewards can be claimed at `now_ms`.
func waiting_at(now_ms: int) -> int:
	var count := 0
	for window: EventWindow in windows:
		if now_ms < window.closes_ms:
			count += window.waiting()
	return count
