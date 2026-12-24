extends "scenario_test.gd"
## Who has the most points in an event. They play with a pack of their own, because the map of the
## other one has room for two bases. A daily reward is worth 10 points there, and a build 5.
##
## On the engine, the players of all scenarios share their events, and a ranking is only final after
## every job that began before the end is counted. So no scenario here leaves one that isn't saved.

const PAGE_SIZE := 50
const SECONDS_UNTIL_READ_AGAIN := 30
## How long the engine waits after a ranking is due.
const FREEZE_DELAY := 35
const SECONDS_IN_EVENT := 100

var ada: OtherPlayer
var bob: OtherPlayer


func pack_folder() -> String:
	return "res://tests/content_with_rankings"


## Bob has as many points as Ada, but later. Nobody else has any.
func test_the_most_points_come_first_and_then_who_had_them_first() -> void:
	await _start_event("race")
	await _look()
	assert_true(client.events.is_ranking_known(_event()))
	assert_eq([_places(), client.events.own_place(_event())], [[], null])

	await _score(ada)
	await pass_time(1)
	await _score(bob)
	await pass_time(SECONDS_UNTIL_READ_AGAIN)
	await _look()
	assert_eq(_places(), [[1, _id_of(ada), 10], [2, _id_of(bob), 10]])
	assert_null(client.events.own_place(_event()))

	await client.daily_reward.claim()
	await _build(client)
	await _save(client)
	await _look()
	assert_eq(_places(), [[1, _own_id(), 15], [2, _id_of(ada), 10], [3, _id_of(bob), 10]])
	assert_true(client.events.own_place(_event()).is_own)
	assert_false(client.events.is_ranking_final(_event()))


## The player has the first points, and Ada has all of hers before the player has as many.
func test_the_last_thing_that_scored_is_what_counts() -> void:
	await _start_event("race")
	await _build(client)
	await _score(ada)
	await _build(client)
	await _save(client)
	await _look()

	assert_eq(_places(), [[1, _id_of(ada), 10], [2, _own_id(), 10]])


func test_shows_what_everybody_looks_like() -> void:
	await _start_event("race")
	await client.alliance.found("Early Birds", "EB")
	await pass_time(1)
	await let_into_alliance(ada, client)
	await ada.client.profile.rename("Ada")
	await _score(ada)
	await pass_time(1)
	await _score(bob)
	await pass_time(1)
	await client.daily_reward.claim()
	await _look()
	var shown: Dictionary[String, Array] = {}
	for place: FourXRankingEntry in client.events.ranking(_event()):
		shown[place.base_id] = [place.name, place.avatar, place.alliance_tag, place.is_own]

	assert_eq(shown[_id_of(ada)], [ada.client.profile.name(), "default", "EB", false])
	assert_eq(shown[_own_id()].slice(1), ["default", "EB", true])
	assert_eq(shown[_id_of(bob)].slice(1), ["default", "", false])


## The build ends without a word of the player's, and only their next order saves it.
func test_counts_what_is_saved() -> void:
	await _start_event("race")
	await _build(client)
	await _look()
	assert_eq(_event().points, 5)
	assert_eq(_places(), [])
	assert_true((await client.daily_reward.claim()).ok)
	await _look()
	assert_eq(_places(), [[1, _own_id(), 15]])


## Ada's build ends while the event runs, and she never comes back. Bob is too late.
func test_is_final_some_time_after_the_end() -> void:
	await _start_event("race")
	await _score(bob)
	assert_true((await ada.client.upgrade("hall")).ok)
	await _look()
	var event := _event()
	await pass_time(SECONDS_IN_EVENT)
	await _build(bob.client)
	await _save(bob.client)
	await _look()
	assert_eq(client.events.all()[0].state, FourXEvent.ENDED)
	assert_eq(_places_in(event), [[1, _id_of(bob), 10]])
	assert_false(client.events.is_ranking_final(event))

	await pass_time(FREEZE_DELAY)
	await run_maintenance()
	await _look(event)
	assert_eq(_places_in(event), [[1, _id_of(bob), 10], [2, _id_of(ada), 5]])
	assert_true(client.events.is_ranking_final(event))

	# The event is gone from the list, and its ranking isn't.
	await pass_time(SECONDS_IN_EVENT)
	restart()
	await client.sign_in()
	await _look(event)
	assert_eq(client.events.all(), [])
	assert_eq(_places_in(event), [[1, _id_of(bob), 10], [2, _id_of(ada), 5]])
	assert_true(client.events.is_ranking_final(event))


func test_the_pack_can_make_everybody_wait_longer() -> void:
	await _start_event("slow-count")
	await _score(ada)
	await _look()
	var event := _event()
	await pass_time(SECONDS_IN_EVENT + 200 + FREEZE_DELAY - 1)
	await run_maintenance()
	await _look(event)
	assert_false(client.events.is_ranking_final(event))
	await pass_time(1)
	await run_maintenance()
	await pass_time(SECONDS_UNTIL_READ_AGAIN)
	await _look(event)
	assert_true(client.events.is_ranking_final(event))
	assert_eq(_places_in(event), [[1, _id_of(ada), 10]])


func test_the_server_forgets_a_ranking_after_a_month() -> void:
	await _start_event("race")
	await _score(ada)
	await _look()
	var event := _event()
	await sleep_days(30)
	await run_maintenance()
	await _look(event)
	assert_eq(_places_in(event), [[1, _id_of(ada), 10]])

	await pass_time(SECONDS_IN_EVENT)
	restart()
	await client.sign_in()
	await _look(event)
	assert_true(client.events.is_ranking_known(event))
	assert_true(client.events.is_ranking_final(event))
	assert_eq(_places_in(event), [])


func test_an_event_that_never_was() -> void:
	await client.sign_in()
	var event := FourXEvent.new()
	event.id = _own_id()
	await _look(event)
	assert_eq([_places_in(event), client.events.is_ranking_final(event)], [[], true])


## Everybody but the player is only there to fill the first page. The player is the last one.
func test_reads_page_by_page() -> void:
	await client.sign_in()
	await add_event("race", 0)
	for index: int in PAGE_SIZE + 1:
		var other := add_player(server)
		lines.append(other.line)
		await other.client.sign_in()
		await other.client.daily_reward.claim()
		await pass_time(1)
		other.client.sign_out()
	await _build(client)
	await _save(client)
	await _look()
	assert_eq(client.events.ranking(_event()).size(), PAGE_SIZE)
	assert_true(client.events.has_more_places(_event()))
	var own := client.events.own_place(_event())
	assert_eq([own.rank, own.points, own.is_own], [PAGE_SIZE + 2, 5, true])

	assert_true((await client.events.more_places(_event())).ok)
	var ids := {}
	for place: FourXRankingEntry in client.events.ranking(_event()):
		assert_eq(place.rank, ids.size() + 1)
		ids[place.base_id] = true
	assert_eq(ids.size(), PAGE_SIZE + 2)
	assert_false(client.events.has_more_places(_event()))


## Three players, and an event that runs from now on.
func _start_event(template_id: String) -> void:
	await client.sign_in()
	ada = join()
	bob = join()
	await ada.client.sign_in()
	await bob.client.sign_in()
	await add_event(template_id, 0)


func _score(player: OtherPlayer) -> void:
	assert_true((await player.client.daily_reward.claim()).ok)


func _build(player: FourXClient) -> void:
	assert_true((await player.upgrade("hall")).ok)
	await pass_time(10)


## The server saves the base with every order. This one changes nothing.
func _save(player: FourXClient) -> void:
	assert_true((await player.profile.set_avatar("default")).ok)


func _event() -> FourXEvent:
	return client.events.all()[0]


## Asks for everything a screen shows, until nothing is on its way any more.
func _look(event: FourXEvent = null) -> void:
	client.events.all()
	await pass_time(0)
	var shown := event if event else _event()
	client.events.ranking(shown)
	client.events.own_place(shown)
	await pass_time(0)
	for index: int in client.events.ranking(shown).size() + 1:
		client.events.ranking(shown)
		client.events.own_place(shown)
		await pass_time(0.1)


## Rank, base and points of everybody.
func _places() -> Array:
	return _places_in(_event())


func _places_in(event: FourXEvent) -> Array:
	return client.events.ranking(event).map(
		func(place: FourXRankingEntry) -> Array: return [place.rank, place.base_id, place.points]
	)


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
