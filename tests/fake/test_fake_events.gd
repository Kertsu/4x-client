extends "../support/client_test.gd"
## Events on the fake server, asked without what the client makes of them.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const BUILDS := {"on": "building.upgraded", "points": 1}


func test_every_rule_that_fits_adds_up() -> void:
	var trainings := {"on": "unit.trained", "points": {"per": "count", "each": 2, "points": 3}}
	await _play_with([_event([BUILDS, _hall_from(3), trainings, BUILDS])])
	server.add_event("sprint")
	server.add_build("hall", 5)
	server.add_training("guard", 5, 6)
	server.skip(5)
	assert_eq(await _points(), [2.0])
	server.skip(1)
	assert_eq(await _points(), [8.0])
	server.add_build("hall", 0)
	server.skip(1)
	assert_eq(await _points(), [15.0])


## Each rule and each fact by itself: a build is worth 1.5, 1.5 and 7.2, which makes 9.
func test_points_are_weighted_and_rounded_down() -> void:
	var heavy := BUILDS.merged({"points": 3, "scopes": {"personal": 2.4}}, true)
	var unseen := BUILDS.merged({"points": 100, "scopes": {"personal": 0}}, true)
	var more := {"scopes": {"personal": 1.5, "alliance": 9}}
	await _play_with([_event([BUILDS, BUILDS, heavy, unseen], more)])
	server.add_event("sprint")
	server.add_build("hall", 1)
	server.add_build("tower", 1)
	server.skip(1)

	assert_eq(await _points(), [18.0])


## The build that brings the last thing missing counts.
func test_nothing_scores_before_the_base_has_what_it_takes() -> void:
	var hall := {"buildingId": "hall", "level": 3}
	await _play_with([_event([BUILDS], {"requires": [hall]})])
	server.add_event("sprint")
	server.add_build("hall", 1)
	server.skip(1)
	assert_eq(await _points(), [0.0])
	assert_eq(await _field("unmet"), [[{"buildingId": "hall", "level": 3.0}]])

	server.add_build("hall", 1)
	server.skip(1)
	assert_eq(await _points(), [1.0])
	assert_eq(await _field("unmet"), [[]])


## The tower ends first, while the hall isn't there yet. So only the hall counts.
func test_a_build_that_ends_together_with_another_does_not_have_it_yet() -> void:
	await _play_with([_event([BUILDS], {"requires": [{"buildingId": "hall", "level": 2}]})])
	server.add_event("sprint")
	server.add_build("tower", 5)
	server.add_build("hall", 5)
	server.skip(5)

	assert_eq(await _points(), [1.0])


func test_the_first_moment_counts_and_the_last_one_does_not() -> void:
	await _play_with([_event([BUILDS])])
	server.add_event("sprint", 5, 10)
	server.add_build("hall", 4.999)
	server.add_build("hall", 5)
	server.add_build("hall", 9.999)
	server.add_build("hall", 10)
	server.skip(20)

	assert_eq(await _points(), [2.0])


func test_an_event_runs_as_long_as_the_pack_or_the_call_says() -> void:
	await _play_with([_event([BUILDS])])
	server.add_event("sprint", 10)
	server.add_event("sprint", 20, 25)
	assert_eq(await _field("startsAt"), [_moment(10), _moment(20)])
	assert_eq(await _field("endsAt"), [_moment(110), _moment(25)])
	assert_eq(await _field("claimEndsAt"), [_moment(170), _moment(85)])

	# To the millisecond. As a number of seconds, this end would be a hair less.
	server.add_event("sprint", 8.29)
	var ends := await _field("endsAt")
	assert_eq(ends, ["2026-01-01T00:01:48.290Z", _moment(110), _moment(25)])


func test_an_event_is_gone_when_the_time_to_claim_is_over() -> void:
	await _play_with([_event([BUILDS])])
	server.add_event("sprint", 0, 10)
	server.skip(69.999)
	assert_eq((await _events()).size(), 1)
	server.skip(0.001)
	assert_eq((await _events()).size(), 0)


## Set up like that, a screen shows it from the start.
func test_an_event_can_have_begun_before_or_be_over() -> void:
	await _play_with([_event([BUILDS])])
	server.add_event("sprint", -50, -10)
	server.add_event("sprint", -20)
	assert_eq(await _field("endsAt"), [_moment(-10), _moment(80)])


func test_an_event_is_for_every_player_and_the_points_are_not() -> void:
	await _play_with([_event([BUILDS])])
	var event_id := server.add_event("sprint")
	server.set_event_points(event_id, 12)
	assert_eq(await _field("reached"), [[true, false]])

	client.sign_out()
	await client.sign_in()
	assert_eq(await _field("eventId"), [event_id])
	assert_eq(await _points(), [0.0])
	assert_eq(await _field("reached"), [[false, false]])


func test_a_tier_is_reached_with_exactly_its_points() -> void:
	await _play_with([_event([BUILDS])])
	var event_id := server.add_event("sprint")
	server.set_event_points(event_id, 9)
	assert_eq(await _field("reached"), [[false, false]])
	server.set_event_points(event_id, 10)
	assert_eq(await _field("reached"), [[true, false]])


func test_an_event_the_pack_does_not_have_never_begins() -> void:
	await _play_with([_event([BUILDS])])
	assert_eq(server.add_event("wand"), "")
	assert_push_error("The fake server's pack has no event wand.")
	assert_eq(await _events(), [])


func test_an_event_that_ends_before_it_begins_never_begins() -> void:
	await _play_with([_event([BUILDS])])
	assert_eq(server.add_event("sprint", 60, 5), "")
	assert_eq(server.add_event("sprint", 5, 5), "")
	assert_push_error_count(2)
	assert_eq(await _events(), [])


func test_what_nobody_claimed_is_paid_once_and_reported_like_on_the_engine() -> void:
	var tiers := [
		{"points": 10, "reward": {"resources": {"food": 5}, "items": {"key": 1}}},
		{"points": 20, "reward": {"resources": {"food": 7}, "items": {"key": 2}}},
		{"points": 30, "reward": {}},
	]
	await _play_with([_event([BUILDS], {"tiers": tiers})])
	var event_id := server.add_event("sprint", 0, 10)
	server.set_event_points(event_id, 25)
	server.skip(1000)
	for look: int in 2:
		var reports: Array = (await _ask("reports")).reports
		assert_eq(reports.size(), 1)
		var report: Dictionary = reports[0]
		assert_eq([report.id], ["event:%s" % event_id])
		assert_eq([report.type, report.at], ["event.rewarded", _moment(70)])
		var expected := {
			"eventId": event_id,
			"templateId": "sprint",
			"points": 25.0,
			"tiers": [0.0, 1.0],
			"allianceId": null,
			"alliancePoints": 0.0,
			"allianceTiers": [],
			"reward": {"resources": {"food": 12.0}, "items": {"key": 3.0}},
		}
		assert_eq([report.payload], [expected])
	assert_eq(client.items_of("key"), 0, "the client hasn't read the base yet")
	var base := await _ask("")
	assert_eq([base.items, base.resources.food.amount], [{"key": 3.0}, 12.0])


## Signs in on a server whose pack has these events. The base starts with a hall.
func _play_with(events: Array) -> void:
	var levels := []
	for level: int in 9:
		levels.append({"buildSeconds": 1})
	var kinds := {
		"resources": [{"id": "food", "defaultStorage": 100}],
		"buildings":
		[{"id": "hall", "startingLevel": 1, "levels": levels}, {"id": "tower", "levels": levels}],
		"units": [{"id": "guard", "trainSeconds": 1, "trainedIn": "hall"}],
		"events": events,
	}
	client.sign_out()
	server = FourXFakeServer.new(PackInMemory.new(kinds), clock)
	line.switch_to(server)
	await client.sign_in()


func _event(rules: Array, more: Dictionary = {}) -> Dictionary:
	var tiers := [{"points": 10, "reward": {}}, {"points": 20, "reward": {}}]
	var plain := {"id": "sprint", "durationSeconds": 100, "claimSeconds": 60, "tiers": tiers}
	return plain.merged(more, true).merged({"rules": rules})


## 5 points for a hall of this level or a better one.
func _hall_from(level: int) -> Dictionary:
	var where := {"buildingId": "hall", "level": {"min": level}}
	return {"on": "building.upgraded", "where": where, "points": 5}


func _events() -> Array:
	return (await _ask("events")).events


## The answer about the base, or about what is under it.
func _ask(part: String) -> Dictionary:
	var path := "/bases/%s/%s" % [sessions.find_session("line").base_id, part]
	return (await _send(RequestScript.read(path.trim_suffix("/")))).body


func _points() -> Array:
	return await _field("points")


## One field of every event. `reached` is that of its tiers.
func _field(field: String) -> Array:
	return (await _events()).map(
		func(event: Dictionary) -> Variant:
			if field == "reached":
				var tiers: Array = event.tiers
				return tiers.map(func(tier: Dictionary) -> bool: return tier.reached)
			return event[field]
	)


func _moment(seconds: float) -> String:
	return IsoTime.from_unix_ms(clock.wall_ms() + int(seconds * 1000))


## Over the client's courier, which gets a new token when a day has passed.
func _send(request: FourXConnection.Request) -> Answer:
	return await client._courier.deliver(request)
