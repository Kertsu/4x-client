extends "support/client_test.gd"
## The ranking of an event: asking and listening, and what is read for it.

const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_UNTIL_OLD := 30
const PAGE_SIZE := 50
## How long the names of a page take, one after the other.
const SECONDS_FOR_NAMES := 6
const SECONDS_IN_EVENT := 100
const FREEZE_DELAY := 35
const SECONDS_PER_DAY := 24 * 3600

const LOOKUP := "/leaderboard"

var events: FourXEvents
var event: FourXEvent
var ada: String
var bob: String
var results: Array[FourXResult]


## Answers everything with something that isn't a ranking.
class Garbler:
	extends FourXConnection

	func address() -> String:
		return ""

	func send(_request: Request) -> Answer:
		return Answer.of(200, JSON.stringify({"entries": "many"}))


## The server while the player's base stands on the map of another world.
class Away:
	extends FourXConnection
	var _server: FourXConnection

	func _init(server: FourXConnection) -> void:
		_server = server

	func address() -> String:
		return _server.address()

	func send(request: Request) -> Answer:
		var answer := await _server.send(request)
		if "mapWorldId" in answer.body:
			answer.body.mapWorldId = "another-world"
		return answer


## With room for many players. A daily reward is worth 10 points, and a build 5.
func pack_folder() -> String:
	return "res://tests/content_with_rankings"


func before_each() -> void:
	super()
	results = []
	events = client.events
	await client.sign_in()
	ada = server.add_player("Ada")
	bob = server.add_player("Bob")
	event = FourXEvent.new()
	event.id = server.add_event("race")
	line.sent.clear()


func test_reads_nothing_for_a_game_that_never_asks() -> void:
	server.set_event_points(event.id, 5, ada)
	_play(120, events.all)

	assert_eq(_lists_read(), 0)
	assert_eq(line.sent_to("/profile"), [])


func test_says_who_is_where() -> void:
	server.set_event_points(event.id, 5, ada)
	server.set_event_points(event.id, 8, bob)
	server.set_event_points(event.id, 6)
	server.set_profile(ada, "default", "", "", "EB")
	assert_eq(events.ranking(event), [])
	assert_eq([events.own_place(event), events.is_ranking_known(event)], [null, false])
	assert_eq(_lists_read(), 0, "a question sends nothing right away")
	_look()

	assert_true(events.is_ranking_known(event))
	assert_eq(_places(), [[1, "Bob", 8], [2, client.profile.name(), 6], [3, "Ada", 5]])
	var places := events.ranking(event)
	assert_eq(places.map(_is_own), [false, true, false])
	assert_eq([places[2].base_id, places[2].avatar, places[2].alliance_tag], [ada, "default", "EB"])
	assert_eq([events.own_place(event).rank, events.own_place(event).is_own], [2, true])
	assert_false(events.is_ranking_final(event))


func test_a_base_on_the_map_of_another_world_is_ranked_at_home() -> void:
	server.set_event_points(event.id, 5, ada)
	server.set_event_points(event.id, 6)
	line.switch_to(Away.new(server))
	client.sign_out()
	await client.sign_in()
	server.set_event_points(event.id, 7)
	client.map.is_known()
	_look()

	assert_true(
		line.sent.any(func(sent: RequestScript) -> bool: return "another-world" in sent.path)
	)
	assert_eq(_places().map(func(place: Array) -> int: return place[2]), [7, 6, 5])
	assert_eq(events.own_place(event).rank, 1)


func test_nobody_has_points() -> void:
	_look()
	assert_eq([events.ranking(event), events.own_place(event)], [[], null])
	assert_eq([events.is_ranking_known(event), events.has_more_places(event)], [true, false])


func test_knows_nothing_without_a_player() -> void:
	client.sign_out()
	var places: Array[FourXRankingEntry] = events.ranking(event)
	assert_eq([places, events.own_place(event)], [[], null])
	assert_false(events.is_ranking_known(event))
	assert_false(events.is_ranking_final(event))
	assert_eq((await events.more_places(event)).reason, FourXResult.NOT_SIGNED_IN)


func test_another_player_starts_anew() -> void:
	server.set_event_points(event.id, 6)
	_look()
	client.sign_out()
	await client.sign_in()
	assert_false(events.is_ranking_known(event))
	_look()

	assert_eq(events.ranking(event).map(_is_own), [false])
	assert_null(events.own_place(event))


func test_a_place_has_no_name_until_the_server_has_told_it() -> void:
	server.set_event_points(event.id, 5, ada)
	line.failing_path = "/profile"
	_look()
	assert_eq(_places(), [[1, "", 5]])
	line.failing_path = ""
	_play(60, _ask_everything)

	assert_eq(_places(), [[1, "Ada", 5]])


func test_is_up_to_date_while_somebody_looks() -> void:
	server.set_event_points(event.id, 5, ada)
	_look()
	server.set_event_points(event.id, 8, bob)
	var told: Array[int] = []
	events.changed.connect(func() -> void: told.append(events.ranking(event).size()))
	_play(SECONDS_UNTIL_OLD + 1, _ask_everything)

	assert_eq(_places(), [[1, "Bob", 8], [2, "Ada", 5]])
	assert_has(told, 2)


func test_reads_every_half_minute_and_not_after_the_last_question() -> void:
	server.set_event_points(event.id, 5, ada)
	_play(90, _ask_everything)
	assert_between(_lists_read(), 3, 4)
	assert_eq(line.sent_to("%s/profile" % ada).size(), 1, "the names are read once")
	clock.advance(1)
	line.sent.clear()
	clock.advance(1000)

	assert_eq(line.sent, [])


func test_the_own_place_alone_reads_no_other_names() -> void:
	server.set_event_points(event.id, 5, ada)
	server.set_event_points(event.id, 4)
	_play(5, events.own_place.bind(event))

	assert_ne(events.own_place(event).name, "")
	assert_eq(line.sent_to("%s/profile" % ada), [])


func test_what_the_player_does_shows_soon() -> void:
	server.set_event_points(event.id, 5, ada)
	_look()
	assert_null(events.own_place(event))
	assert_true((await client.daily_reward.claim()).ok)
	line.sent.clear()
	_play(1, _ask_everything)

	assert_eq([events.own_place(event).rank, events.own_place(event).points], [1, 10])
	assert_eq(line.sent_to("%s/profile" % ada), [], "an order changes no names")


func test_a_claim_does_not_wait_for_the_ranking() -> void:
	server.set_event_points(event.id, 5)
	_look()
	line.sent.clear()
	assert_true((await events.claim(event.id, 0)).ok)

	assert_eq(_lists_read(), 0)


func test_another_picture_of_the_player_shows_soon() -> void:
	server.set_event_points(event.id, 5)
	_look()
	server.set_profile(_own_id(), "other")
	assert_true((await client.profile.set_motto("")).ok)
	_look()

	assert_eq([events.ranking(event)[0].avatar, events.own_place(event).avatar], ["other", "other"])


func test_another_tag_of_the_player_shows_soon() -> void:
	server.set_event_points(event.id, 5)
	_look()
	assert_true((await client.alliance.found("Early Birds", "EB")).ok)
	_look()

	assert_eq(events.ranking(event)[0].alliance_tag, "EB")


func test_follows_the_end_and_the_freeze() -> void:
	server.set_event_points(event.id, 5, ada)
	server.add_build("hall", SECONDS_IN_EVENT - 1)
	_look()
	_play(SECONDS_IN_EVENT + FREEZE_DELAY - 1, _ask_everything)
	assert_false(events.is_ranking_final(event))
	_play(SECONDS_UNTIL_OLD + 2, _ask_everything)

	assert_true(events.is_ranking_final(event))
	assert_eq(_places(), [[1, "Ada", 5], [2, client.profile.name(), 5]])


func test_a_final_one_is_not_read_again() -> void:
	server.set_event_points(event.id, 5, ada)
	_look()
	clock.advance(SECONDS_IN_EVENT + FREEZE_DELAY)
	_look()
	assert_true(events.is_ranking_final(event))
	line.sent.clear()
	await client.daily_reward.claim()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_play(120, _ask_everything)
	let_phone_sleep(3600)
	_play(10, _ask_everything)

	assert_eq(_lists_read(), 0)
	assert_eq(_places(), [[1, "Ada", 5]])


func test_a_final_one_stays_when_the_server_forgets_it() -> void:
	server.set_event_points(event.id, 5, ada)
	clock.advance(SECONDS_IN_EVENT + FREEZE_DELAY)
	_look()
	server.skip(30 * SECONDS_PER_DAY)
	_play(120, _ask_everything)

	assert_eq(_places(), [[1, "Ada", 5]])
	assert_true(events.is_ranking_final(event))


func test_one_that_the_server_has_forgotten_is_empty_for_good() -> void:
	server.set_event_points(event.id, 5, ada)
	_look()
	server.skip(SECONDS_IN_EVENT + 30 * SECONDS_PER_DAY)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	assert_eq(events.ranking(event), [])
	assert_eq([events.is_ranking_known(event), events.is_ranking_final(event)], [true, true])
	line.sent.clear()
	_play(120, _ask_everything)

	assert_eq(_lists_read(), 0)
	assert_true((await events.more_places(event)).ok)


func test_keeps_what_it_knows_without_a_connection() -> void:
	server.set_event_points(event.id, 5, ada)
	_look()
	line.is_cut = true
	server.set_event_points(event.id, 8, bob)
	_play(100, _ask_everything)
	assert_eq(_places(), [[1, "Ada", 5]])
	line.is_cut = false
	_play(40, _ask_everything)

	assert_eq(_places(), [[1, "Bob", 8], [2, "Ada", 5]])


func test_more_places_come_when_a_game_wants_them() -> void:
	_fill(120)
	assert_false(events.has_more_places(event))
	_look()
	assert_eq(_ranks(), range(1, 51))
	assert_true(events.has_more_places(event))
	assert_true((await events.more_places(event)).ok)
	assert_eq(_ranks(), range(1, 101))
	assert_true((await events.more_places(event)).ok)
	assert_eq(_ranks(), range(1, 121))
	assert_false(events.has_more_places(event))
	line.sent.clear()
	assert_true((await events.more_places(event)).ok)

	assert_eq(line.sent, [])
	assert_eq(_twice(), [])


func test_tells_of_more_places() -> void:
	_fill(60)
	_look()
	var told: Array[int] = []
	events.changed.connect(func() -> void: told.append(events.ranking(event).size()))
	assert_true((await events.more_places(event)).ok)

	assert_eq(told, [60])


func test_more_places_before_anything_is_known_are_the_first() -> void:
	_fill(60)
	assert_true((await events.more_places(event)).ok)
	assert_eq(_ranks(), range(1, 51))


## The screen is drawn again for every one of them.
func test_the_names_come_at_most_ten_in_a_second() -> void:
	events.changed.connect(_ask_everything)
	_fill(60)
	_look()
	line.sent.clear()
	_play(2, _ask_everything)
	assert_between(line.sent_to("/profile").size(), 15, 21)
	_play(SECONDS_FOR_NAMES, _ask_everything)

	assert_eq(events.ranking(event).filter(_has_no_name), [])


## Somebody from the last page is the first one now, and somebody from the first page the last.
func test_all_pages_are_up_to_date_and_nobody_is_there_twice() -> void:
	var ids := _fill(120)
	_look()
	await events.more_places(event)
	await events.more_places(event)
	server.set_event_points(event.id, 1000, ids[119])
	server.set_event_points(event.id, 1, ids[0])
	var sizes: Dictionary[int, bool] = {}
	events.changed.connect(func() -> void: sizes[events.ranking(event).size()] = true)
	_play(SECONDS_UNTIL_OLD + 1, _ask_everything)

	assert_eq(sizes.keys(), [120], "it never gets shorter on the way")
	assert_eq(_ranks(), range(1, 121))
	assert_eq(_twice(), [])
	var places := events.ranking(event)
	assert_eq([places[0].base_id, places[119].base_id], [ids[119], ids[0]])


## Between the two reads the server hears that the first one has more points than anybody had, and
## that another one of the first page has lost some.
func test_nobody_is_there_twice_when_points_move_between_two_pages() -> void:
	var ids := _fill(70)
	_look()
	server.set_event_points(event.id, 25, ids[10])
	assert_true((await events.more_places(event)).ok)

	assert_eq(_twice(), [])
	assert_eq(events.ranking(event).size(), 70)


func test_a_second_call_waits_for_the_same_places() -> void:
	_fill(200)
	_look()
	line.sent.clear()
	server.answer_delay_seconds = 1
	_start(events.more_places.bind(event))
	_start(events.more_places.bind(event))
	clock.advance(3)

	assert_eq(results.map(_is_ok), [true, true])
	assert_eq(_ranks(), range(1, 101))
	assert_eq(_lists_read(), 1)


## The first page is on its way when the player wants more places.
func test_more_places_while_the_first_page_is_read_again() -> void:
	_fill(120)
	_look()
	clock.advance(SECONDS_UNTIL_OLD)
	server.set_event_points(event.id, 1000, ada)
	server.answer_delay_seconds = 1
	events.ranking(event)
	clock.advance(0.5)
	_start(events.more_places.bind(event))
	_play(5, _ask_everything)

	assert_eq(results.map(_is_ok), [true])
	assert_eq(_ranks(), range(1, 101))
	assert_eq(events.ranking(event)[0].base_id, ada, "the newer first page counts")


func test_more_places_while_all_are_read_again() -> void:
	_fill(200)
	_look()
	await events.more_places(event)
	clock.advance(SECONDS_UNTIL_OLD)
	server.answer_delay_seconds = 1
	events.ranking(event)
	clock.advance(1.5)
	_start(events.more_places.bind(event))
	clock.advance(5)

	assert_eq(results.map(_is_ok), [true])
	assert_eq(_ranks(), range(1, 151))


## The order makes the list old while its next page is on the way.
func test_an_order_while_more_places_are_read() -> void:
	_fill(200)
	_look()
	server.answer_delay_seconds = 1
	_start(events.more_places.bind(event))
	clock.advance(0.5)
	_start(client.upgrade.bind("hall"))
	_play(10, _ask_everything)

	assert_eq(results.map(_is_ok), [true, true])
	assert_eq(_ranks(), range(1, 101))


func test_more_places_without_a_connection_leave_the_list_as_it_was() -> void:
	_fill(120)
	_look()
	line.is_cut = true
	_start(events.more_places.bind(event))
	clock.advance(40)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.is_cut = false
	_play(SECONDS_UNTIL_OLD + 1, _ask_everything)
	assert_eq(_ranks(), range(1, 51), "it has to be asked for again")
	assert_true((await events.more_places(event)).ok)

	assert_eq(_ranks(), range(1, 101))


func test_a_page_that_can_not_be_read_changes_nothing() -> void:
	_fill(120)
	_look()
	line.switch_to(Garbler.new())
	assert_eq((await events.more_places(event)).reason, FourXResult.ANSWER_UNREADABLE)

	assert_eq(_ranks(), range(1, 51))
	assert_true(events.has_more_places(event))


## Nobody waits for the second page here, so the base and the quests go before it.
func test_a_further_page_that_fails_holds_up_nothing_else() -> void:
	_fill(120)
	_look()
	assert_true((await events.more_places(event)).ok)
	line.failing_path = line.sent[-1].path.get_slice("&after=", 1)
	_play(SECONDS_UNTIL_OLD + 1, _ask_everything)
	line.sent.clear()
	client.quests.all()
	_play(1, _ask_everything)
	assert_eq(line.sent_to("/quests").size(), 1)
	assert_true(client.quests.is_known())
	_play(2 * SECONDS_UNTIL_OLD, _ask_everything)
	assert_eq(_ranks(), range(1, 101), "the old list stays, with all its pages")

	line.failing_path = ""
	server.set_event_points(event.id, 1000, ada)
	_play(2 * SECONDS_UNTIL_OLD, _ask_everything)
	assert_eq(_ranks(), range(1, 101))
	assert_eq(events.ranking(event)[0].base_id, ada)


## Each order makes the list old, and six pages take longer than that.
func test_a_long_list_comes_in_while_the_player_gives_orders() -> void:
	_fill(300)
	_look()
	for page: int in 5:
		assert_true((await events.more_places(event)).ok)
	_play(60, _ask_everything)
	server.set_event_points(event.id, 1000, ada)
	server.answer_delay_seconds = 0.2
	var tries := 0
	while events.ranking(event)[0].base_id != ada and tries < 20:
		tries += 1
		_start(client.profile.set_avatar.bind("default"))
		_play(1.5, _ask_everything)

	assert_lt(tries, 20)
	assert_eq(events.ranking(event).size(), 300)


func test_only_the_pages_that_a_game_waits_for_go_first() -> void:
	_fill(120)
	_look()
	assert_true((await events.more_places(event)).ok)
	assert_eq(_further_pages().map(_goes_first), [true])
	_play(SECONDS_UNTIL_OLD + 1, _ask_everything)

	assert_eq(_further_pages().map(_goes_first), [true, false])


## Two widgets that scroll, for example.
func test_whoever_hears_of_more_places_can_ask_for_the_next_ones() -> void:
	_fill(250)
	_look()
	server.answer_delay_seconds = 0.1
	var sizes: Array[int] = []
	var ask := func() -> void:
		if events.ranking(event).size() == 100:
			await events.more_places(event)
			sizes.append(events.ranking(event).size())
	events.changed.connect(ask, CONNECT_ONE_SHOT)
	events.changed.connect(func() -> void: await ask.call(), CONNECT_ONE_SHOT)
	_start(events.more_places.bind(event))
	clock.advance(3)

	assert_eq(sizes, [150, 150])


func test_there_is_no_button_for_places_that_the_server_has_forgotten() -> void:
	_fill(120)
	clock.advance(SECONDS_IN_EVENT + FREEZE_DELAY)
	_look()
	server.skip(30 * SECONDS_PER_DAY)
	assert_true(events.has_more_places(event))
	assert_eq((await events.more_places(event)).reason, "UNKNOWN_EVENT")

	assert_false(events.has_more_places(event))
	assert_eq(_ranks(), range(1, 51))


## The id of one has the moment in it at which it begins.
func test_asks_for_an_event_of_a_schedule() -> void:
	event.id = "%s:2026-01-01T00:00:00.000Z" % ada
	_look()

	var asked := line.sent.filter(
		func(request: RequestScript) -> bool:
			return request.path.begins_with("/events/%s/leaderboard?" % event.id.uri_encode())
	)
	assert_eq(asked.size(), 1)


func test_signing_out_ends_the_wait_for_more_places() -> void:
	_fill(120)
	_look()
	server.answer_delay_seconds = 1
	_start(events.more_places.bind(event))
	clock.advance(0.5)
	client.sign_out()
	clock.advance(40)

	assert_eq(results.map(_is_ok), [false])
	assert_eq(events.ranking(event), [])


func test_what_a_game_gets_is_its_own() -> void:
	server.set_event_points(event.id, 5, ada)
	server.set_event_points(event.id, 4)
	_look()
	var places := events.ranking(event)
	places[0].points = 99
	places.clear()
	events.own_place(event).points = 99

	assert_eq(_places(), [[1, "Ada", 5], [2, client.profile.name(), 4]])


func test_the_names_of_two_rankings_come_no_faster_than_those_of_one() -> void:
	var other := FourXEvent.new()
	other.id = server.add_event("slow-count")
	for base_id: String in _fill(40):
		server.set_event_points(other.id, 5, base_id)
	for index: int in 20:
		server.set_event_points(other.id, 6, server.add_player("Other %d" % index))
	var ask := func() -> void:
		events.ranking(event)
		events.ranking(other)
	events.changed.connect(ask)
	_play(1, ask)
	line.sent.clear()
	_play(2, ask)
	assert_between(line.sent_to("/profile").size(), 15, 21)
	line.sent.clear()
	_play(SECONDS_FOR_NAMES, ask)

	assert_eq(events.ranking(event).filter(_has_no_name), [])
	assert_eq(events.ranking(other).filter(_has_no_name), [])
	assert_lt(line.sent_to("/profile").size(), 45, "whoever is in both is read once")


func test_reads_no_names_for_a_ranking_that_nobody_looks_at_any_more() -> void:
	var other := FourXEvent.new()
	other.id = server.add_event("slow-count")
	server.set_event_points(other.id, 5, ada)
	_fill(40)
	_look()
	_play(2, events.ranking.bind(other))
	line.sent.clear()
	_play(5, events.ranking.bind(other))

	assert_eq(line.sent_to("/profile"), [])


func test_keeps_the_names_of_those_in_a_ranking_and_no_others() -> void:
	var ids := _fill(20)
	_play(10, _ask_everything)
	line.sent.clear()
	server.set_event_points(event.id, 0, ids[0])
	_play(2 * SECONDS_UNTIL_OLD, _ask_everything)

	assert_eq(line.sent_to("/profile"), [])
	assert_eq(events._rankings._profiles.base_ids().size(), 19)


func test_the_next_list_of_one_ranking_leaves_the_names_of_another() -> void:
	var other := FourXEvent.new()
	other.id = server.add_event("slow-count")
	server.set_event_points(event.id, 5, ada)
	server.set_event_points(other.id, 7, bob)
	_play(2, events.ranking.bind(other))
	_play(2 * SECONDS_UNTIL_OLD, _ask_everything)
	line.is_cut = true

	assert_eq(_places(other), [[1, "Bob", 7]])


func test_rankings_of_two_events_side_by_side() -> void:
	var other := FourXEvent.new()
	other.id = server.add_event("slow-count")
	server.set_event_points(event.id, 5, ada)
	server.set_event_points(other.id, 7, bob)
	_play(
		3,
		func() -> void:
			events.ranking(event)
			events.ranking(other)
	)

	assert_eq(_places(), [[1, "Ada", 5]])
	assert_eq(_places(other), [[1, "Bob", 7]])


## So many neighbours, the first one with the most points.
func _fill(count: int) -> Array[String]:
	var ids: Array[String] = []
	for index: int in count:
		ids.append(server.add_player("Player %d" % index))
		server.set_event_points(event.id, 10 + count - index, ids[index])
	return ids


func _look() -> void:
	_play(1, _ask_everything)


func _ask_everything() -> void:
	events.ranking(event)
	events.own_place(event)
	events.is_ranking_final(event)
	client.profile.name()


## A screen that asks four times a second.
func _play(seconds: float, ask: Callable) -> void:
	for quarter: int in roundi(seconds * 4):
		ask.call()
		clock.advance(0.25)
	ask.call()


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _places(of: FourXEvent = event) -> Array:
	return events.ranking(of).map(
		func(place: FourXRankingEntry) -> Array: return [place.rank, place.name, place.points]
	)


func _ranks() -> Array:
	return events.ranking(event).map(func(place: FourXRankingEntry) -> int: return place.rank)


## Whoever is in the list more than once.
func _twice() -> Array:
	var ids := events.ranking(event).map(
		func(place: FourXRankingEntry) -> String: return place.base_id
	)
	return ids.filter(func(id: String) -> bool: return ids.count(id) > 1)


func _is_own(place: FourXRankingEntry) -> bool:
	return place.is_own


func _has_no_name(place: FourXRankingEntry) -> bool:
	return place.name == ""


func _is_ok(result: FourXResult) -> bool:
	return result.ok


func _further_pages() -> Array:
	return line.sent.filter(
		func(request: RequestScript) -> bool:
			return "/leaderboard" in request.path and "&after=" in request.path
	)


func _goes_first(request: RequestScript) -> bool:
	return request.is_awaited


func _lists_read() -> int:
	var lists := line.sent.filter(
		func(request: RequestScript) -> bool:
			return request.path.get_slice("?", 0).ends_with(LOOKUP)
	)
	return lists.size()


func _own_id() -> String:
	return sessions.find_session("line").base_id
