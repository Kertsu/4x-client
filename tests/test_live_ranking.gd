extends "support/live_pack_test.gd"
## A new pack comes while the player looks at the ranking of an event.

const EVENTS := "events.json"
const EVENT_SECONDS := 60
const FREEZE_DELAY := 35
const SETTLE_SECONDS := 100

var event: FourXEvent
var ada: String


func before_each() -> void:
	await super()
	event = FourXEvent.new()
	event.id = server.add_event("busy-hands", 0, EVENT_SECONDS)
	server.set_event_points(event.id, 5)
	ada = server.add_player("Ada")
	server.set_event_points(event.id, 3, ada)
	_look_for(1)
	line.sent.clear()


func test_the_ranking_stays_when_a_new_pack_comes() -> void:
	var names := client.events.ranking(event).map(_name_of)
	assert_eq([names.size(), names[1]], [2, "Ada"])
	server.set_event_points(event.id, 7)
	server.update_pack(_pack_that_waits())
	var shown: Dictionary[Array, bool] = {}
	client.events.changed.connect(
		func() -> void: shown[client.events.ranking(event).map(_name_of)] = true
	)
	# The client hears of it with the next thing that it reads.
	_look_for(35)

	assert_eq(prices.size(), 1, "it is there")
	assert_eq(shown.keys(), [names], "nobody vanished, and no name")
	assert_eq(client.events.own_place(event).points, 7, "it was read again")


func test_a_new_pack_can_move_the_moment_it_is_final() -> void:
	server.update_pack(_pack_that_waits())
	_look_for(EVENT_SECONDS + SETTLE_SECONDS + FREEZE_DELAY - 5)
	assert_false(client.events.is_ranking_final(event))
	_look_for(40)

	assert_true(client.events.is_ranking_final(event))


func test_a_final_one_stays_final_with_a_new_pack() -> void:
	_look_for(EVENT_SECONDS + FREEZE_DELAY + 31)
	assert_true(client.events.is_ranking_final(event))
	server.update_pack(_pack_that_waits())
	line.sent.clear()
	_look_for(60)

	assert_eq(prices.size(), 1)
	assert_true(client.events.is_ranking_final(event))
	assert_eq(client.events.own_place(event).points, 5)
	assert_false(line.sent.any(_is_for_a_ranking))


## The server counts for a while after the end of every event.
func _pack_that_waits() -> ChangedPack:
	var events: Array = old_pack.content_of(EVENTS)
	for each: Dictionary in events:
		each["settleSeconds"] = SETTLE_SECONDS
	return ChangedPack.new(PACK_FOLDER, {EVENTS: events})


func _name_of(place: FourXRankingEntry) -> String:
	return place.name


func _look_for(seconds: float) -> void:
	for quarter: int in roundi(seconds * 4):
		client.events.all()
		client.events.ranking(event)
		client.events.own_place(event)
		clock.advance(0.25)


func _is_for_a_ranking(request: FourXConnection.Request) -> bool:
	return "/leaderboard" in request.path
