extends "../support/client_test.gd"
## What a final ranking wins on the fake server.

const SECONDS_UNTIL_FINAL := 100 + 35
const SECONDS_PER_DAY := 24 * 3600

var event_id: String


func pack_folder() -> String:
	return "res://tests/content_with_prizes"


func before_each() -> void:
	super()
	await client.sign_in()
	event_id = server.add_event("race")


func test_the_place_decides() -> void:
	var rivals: Array[String] = []
	for index: int in 4:
		rivals.append(server.add_player())
	for own_place: int in [1, 2, 3, 4]:
		event_id = server.add_event("race")
		server.set_event_points(event_id, 50)
		for index: int in own_place - 1:
			server.set_event_points(event_id, 100, rivals[index])
		server.skip(SECONDS_UNTIL_FINAL)
	_look()

	var rewards := client.prizes.all().map(
		func(prize: FourXPrize) -> Dictionary: return prize.reward.resources
	)
	assert_eq(rewards, [{"food": 20}, {"food": 20}, {"food": 450, "gems": 3}])


func test_without_points_nobody_wins() -> void:
	server.set_event_points(event_id, 5)
	server.set_event_points(event_id, 0)
	server.skip(SECONDS_UNTIL_FINAL)
	_look()
	assert_eq(client.prizes.waiting(), 0)


func test_every_ranking_pays_once() -> void:
	server.set_event_points(event_id, 5)
	server.skip(SECONDS_UNTIL_FINAL)
	server.skip(SECONDS_UNTIL_FINAL)
	_look()
	assert_eq(client.prizes.waiting(), 1)


func test_goes_by_the_rules_from_when_somebody_had_points() -> void:
	var later := server.add_event("race")
	var ada := server.add_player("Ada")
	server.set_event_points(event_id, 5, ada)
	server.set_event_points(later, 0, ada)
	server.update_pack(FourXPackFolder.new("res://tests/content_with_prizes_next"))
	server.set_event_points(event_id, 6)
	server.skip(SECONDS_UNTIL_FINAL - 1)
	server.set_event_points(later, 6)
	server.skip(1)
	_look()

	var rewards := client.prizes.all().map(
		func(prize: FourXPrize) -> Array: return [prize.details.eventId, prize.reward.resources]
	)
	assert_eq(rewards.size(), 2)
	assert_has(rewards, [event_id, {"food": 450, "gems": 3}])
	assert_has(rewards, [later, {"food": 7}])


## The engine goes on while the phone sleeps, so the prizes are won on the way.
func test_a_prize_is_won_when_its_ranking_was_due() -> void:
	var began_ms := server._now_ms()
	server.set_event_points(event_id, 5)
	var later := server.add_event("race", 0, 200)
	server.set_event_points(later, 5)
	var last := server.add_event("keepsake", 0, 300)
	server.set_event_points(last, 5)
	server.skip(3600)
	_look()
	assert_eq(
		client.prizes.all().map(func(prize: FourXPrize) -> int: return prize.won_ms - began_ms),
		[335_000, 235_000, 135_000]
	)

	event_id = server.add_event("race")
	server.set_event_points(event_id, 5)
	server.skip(10 * SECONDS_PER_DAY)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	assert_eq(client.prizes.waiting(), 1, "only the one without an end is left")


func test_capital_letters_make_no_difference_in_an_id() -> void:
	server.add_prize({"food": 5})
	_look()

	assert_true((await client.prizes.claim(client.prizes.all()[0].id.to_upper())).ok)


func test_a_place_in_an_event_has_all_that_the_engine_writes() -> void:
	server.add_prize({"food": 5})
	_look()
	var details := client.prizes.all()[0].details
	assert_eq([details.templateId, details.rank, details.allianceRank], ["race", 1.0, null])
	assert_eq(details.size(), 7)
	server.skip(1)
	server.add_prize({"food": 5}, {}, INF, "event.ranked", {"rank": null, "allianceRank": 2})
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	details = client.prizes.all()[0].details
	assert_eq([details.templateId, details.rank, details.allianceRank], ["race", null, 2.0])


## Both fit, but not together.
func test_says_of_each_prize_alone_what_would_not_fit() -> void:
	for index: int in 2:
		server.add_prize({"food": 300})
	var view := server._prizes.to_view(server._base_now(), server._now_ms())
	var shown: Array = view.prizes
	var lost := shown.map(func(prize: Dictionary) -> Dictionary: return prize.preview.overflow)
	assert_eq([lost, client.storage_of("food")], [[{}, {}], 500.0])


func test_a_prize_of_one_player_is_no_other_players() -> void:
	var ada := add_player(server)
	await ada.client.sign_in()
	server.add_prize({"food": 5})
	client.prizes.all()
	ada.client.prizes.all()
	clock.advance(0)
	assert_eq([client.prizes.waiting(), ada.client.prizes.waiting()], [0, 1])


func test_a_prize_for_the_next_player() -> void:
	client.sign_out()
	server = FourXFakeServer.new(FourXPackFolder.new(pack_folder()), clock)
	server.add_prize({"food": 5}, {}, SECONDS_PER_DAY)
	line.switch_to(server)
	await client.sign_in()
	_look()
	assert_eq(client.prizes.all()[0].reward.resources, {"food": 5})


func _look() -> void:
	client.prizes.all()
	clock.advance(0)
