extends GutTest
## What the client makes of the engine's answer about events, and how it goes on by the clock.

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const EventList := preload("res://addons/4x_client/event/event_list.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")

const BEGIN := "2026-03-03T12:00:00.000Z"
const END := "2026-03-03T13:00:00.000Z"
const CLOSE := "2026-03-03T13:10:00.000Z"

const SCHEDULE := "0b7d7b0e-6c5f-4e0e-9d57-2f6b9f1f7a11"


func test_says_what_the_server_said() -> void:
	var tiers := [_tier(10, true), _tier(25, false)]
	var event := _only(_view({"points": 12, "tiers": tiers}), BEGIN)

	assert_eq([event.id, event.template_id, event.points], ["one", "sprint", 12])
	assert_eq(event.missing, [])
	assert_eq([event.tiers[0].points, event.tiers[0].is_reached], [10, true])
	assert_eq([event.tiers[1].points, event.tiers[1].is_reached], [25, false])
	assert_eq(event.tiers[1].reward.resources, {"food": 25})
	assert_eq(event.tiers[1].reward.items, {"key": 1})


func test_the_state_changes_at_its_very_moment() -> void:
	var list := _list([_view()])
	assert_eq(_state_at(list, _ms(BEGIN) - 1), ["upcoming", BEGIN])
	assert_eq(_state_at(list, _ms(BEGIN)), ["active", END])
	assert_eq(_state_at(list, _ms(END) - 1), ["active", END])
	assert_eq(_state_at(list, _ms(END)), ["ended", CLOSE])
	assert_eq(_state_at(list, _ms(CLOSE) - 1), ["ended", CLOSE])
	assert_eq(_state_at(list, _ms(CLOSE)), [])


func test_an_event_without_time_to_claim_is_gone_when_it_ends() -> void:
	var list := _list([_view({"claimEndsAt": END})])
	assert_eq(_state_at(list, _ms(END) - 1), ["active", END])
	assert_eq(_state_at(list, _ms(END)), [])


func test_says_which_rewards_wait() -> void:
	var got := _tier(5, true).merged({"claimed": true}, true)
	var event := _only(_view({"tiers": [got, _tier(10, true), _tier(25, false)]}), BEGIN)

	assert_eq(event.tiers.map(func(tier: FourXEventTier) -> int: return tier.index), [0, 1, 2])
	assert_eq(_flags(event, "is_claimed"), [true, false, false])
	assert_eq(_flags(event, "is_waiting"), [false, true, false])
	assert_eq(IsoTime.from_unix_ms(event.closes_ms), CLOSE)


func test_rewards_wait_until_their_event_closes() -> void:
	var sooner := {"claimEndsAt": END, "tiers": [_tier(10, true), _tier(20, true)]}
	var list := _list([_view(sooner), _view({"tiers": [_tier(10, true), _tier(20, false)]})])
	assert_eq(list.waiting_at(_ms(END) - 1), 3)
	assert_eq(list.waiting_at(_ms(END)), 1)
	assert_eq(list.waiting_at(_ms(CLOSE) - 1), 1)
	assert_eq(list.waiting_at(_ms(CLOSE)), 0)


## The answer was on its way for a moment, or the client knows it since a while.
func test_the_times_count_and_not_the_state_in_the_answer() -> void:
	assert_eq(_only(_view({"state": "upcoming"}), BEGIN).state, FourXEvent.ACTIVE)
	assert_eq(_only(_view({"state": "active"}), END).state, FourXEvent.ENDED)


## They are of one schedule, so their ids begin the same.
func test_tells_the_events_of_a_schedule_apart() -> void:
	var first := "%s:%s" % [SCHEDULE, BEGIN]
	var second := "%s:%s" % [SCHEDULE, END]
	var next := {"startsAt": END, "endsAt": CLOSE, "claimEndsAt": CLOSE, "eventId": second}
	var events := _list([_view({"eventId": first}), _view(next)]).events_at(_base(1), _ms(BEGIN))

	assert_eq(events.map(func(event: FourXEvent) -> String: return event.id), [first, second])
	assert_eq(events[0].template_id, events[1].template_id)


func test_a_level_that_the_base_has_by_now_is_not_missing() -> void:
	var hall := {"buildingId": "hall", "level": 2}
	var either := {"anyOf": [{"buildingId": "hall", "level": 3}, {"researchId": "a", "level": 1}]}
	var list := _list([_view({"unmet": [hall, either]})])

	var event := list.events_at(_base(1), _ms(BEGIN))[0]
	assert_eq(event.missing.size(), 2)
	assert_eq(event.missing[0].reason, "PREREQUISITE_NOT_MET")
	assert_eq([event.missing[0].any_of[0].id, event.missing[0].any_of[0].level], ["hall", 2])
	event = list.events_at(_base(2), _ms(BEGIN))[0]
	assert_eq(event.missing.size(), 1)
	assert_eq(event.missing[0].any_of.size(), 2)
	assert_eq(list.events_at(_base(3), _ms(BEGIN))[0].missing, [])


func test_nothing_is_missing_once_an_event_has_ended() -> void:
	var list := _list([_view({"unmet": [{"buildingId": "hall", "level": 2}]})])

	assert_eq(list.events_at(_base(1), _ms(BEGIN) - 1)[0].missing.size(), 1)
	assert_eq(list.events_at(_base(1), _ms(END) - 1)[0].missing.size(), 1)
	assert_eq(list.events_at(_base(1), _ms(END))[0].missing, [])


func test_what_a_game_does_with_an_event_changes_no_other() -> void:
	var list := _list([_view({"tiers": [_tier(10, true)]})])
	list.events_at(_base(1), _ms(BEGIN))[0].tiers.clear()

	assert_eq(list.events_at(_base(1), _ms(BEGIN))[0].tiers.size(), 1)


func test_is_old_after_a_minute() -> void:
	assert_eq(_list([_view()]).old_from_ms, _ms(BEGIN) + 60_000)
	assert_eq(_list([]).old_from_ms, _ms(BEGIN) + 60_000)


func _list(views: Array) -> EventList:
	var problems: Array[String] = []
	var list := EventList.of(JsonRecord.of({"events": views}, "", problems), _ms(BEGIN))
	assert_eq(problems, [])
	return list


func _only(view: Dictionary, at: String) -> FourXEvent:
	return _list([view]).events_at(_base(1), _ms(at))[0]


## The state and until when it holds. Empty when the event is gone.
func _state_at(list: EventList, now_ms: int) -> Array:
	var events := list.events_at(_base(1), now_ms)
	if events.is_empty():
		return []

	return [events[0].state, IsoTime.from_unix_ms(events[0].changes_ms)]


func _flags(event: FourXEvent, flag: String) -> Array:
	return event.tiers.map(func(tier: FourXEventTier) -> bool: return tier.get(flag))


func _base(hall_level: int) -> BaseState:
	var base := BaseState.new()
	base._levels["hall"] = PackedInt32Array([hall_level])
	return base


## As the engine describes an event, with `changes`.
func _view(changes: Dictionary = {}) -> Dictionary:
	var plain := {
		"eventId": "one",
		"templateId": "sprint",
		"startsAt": BEGIN,
		"endsAt": END,
		"claimEndsAt": CLOSE,
		"state": "active",
		"points": 0,
		"eligible": true,
		"unmet": [],
		"tiers": [],
		"alliance": null,
	}
	return plain.merged(changes, true)


func _tier(points: int, is_reached: bool) -> Dictionary:
	return {
		"points": points,
		"reward": {"resources": {"food": points}, "items": {"key": 1}},
		"reached": is_reached,
		"claimed": false,
	}


func _ms(moment: String) -> int:
	return IsoTime.to_unix_ms(moment)
