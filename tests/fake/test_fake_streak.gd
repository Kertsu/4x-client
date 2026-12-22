extends "../support/client_test.gd"
## The daily reward on the fake server, asked without what the client makes of it.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_PER_DAY := 24 * 3600

const DAYS := [{"reward": {"resources": {"food": 5}}}, {"reward": {"items": {"key": 1}}}]


func test_the_streak_grows_every_day_and_ends_with_a_missed_one() -> void:
	await _play_with({"days": DAYS})
	assert_eq(await _status(), [0.0, false, {"food": 5.0}])
	await _send(_claim())
	assert_eq(await _status(), [1.0, true, {}])

	server.skip(SECONDS_PER_DAY)
	assert_eq(await _status(), [1.0, false, {}])
	await _send(_claim())
	assert_eq(await _status(), [2.0, true, {}])

	server.skip(2 * SECONDS_PER_DAY)
	assert_eq(await _status(), [0.0, false, {"food": 5.0}])


func test_days_of_grace_can_be_missed() -> void:
	await _play_with({"days": DAYS, "graceDays": 2})
	await _send(_claim())
	server.skip(3 * SECONDS_PER_DAY)
	assert_eq(await _status(), [1.0, false, {}])

	server.skip(SECONDS_PER_DAY)
	assert_eq(await _status(), [0.0, false, {"food": 5.0}])


func test_a_claim_gives_what_there_is_room_for() -> void:
	await _play_with({"days": DAYS})
	server.set_amount("food", 97)
	assert_eq(await _claim_resources(), {"food": 3.0})


func test_what_is_above_the_limit_stays() -> void:
	await _play_with({"days": DAYS})
	server.set_amount("food", 140)
	assert_eq(await _claim_resources(), {"food": 0.0})
	assert_eq(client.amount_of("food"), 0)

	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(client.amount_of("food"), 140)


func test_a_claim_that_is_sent_again_gives_the_first_answer() -> void:
	await _play_with({"days": DAYS})
	var claim := _claim()
	var first := await _send(claim)
	server.skip(SECONDS_PER_DAY)
	var second := await _send(claim)

	assert_eq(second.status, first.status)
	assert_eq(second.body, first.body)
	assert_eq(await _status(), [1.0, false, {}])


func test_refuses_a_claim_with_the_status_of_the_engine() -> void:
	await _play_with({"days": DAYS})
	await _send(_claim())
	var second := await _send(_claim())
	assert_eq([second.status, second.code()], [409, "ALREADY_SIGNED_IN"])

	await _play_with(null)
	var disabled := await _send(_claim())
	assert_eq([disabled.status, disabled.code()], [404, "SIGN_IN_DISABLED"])
	var body := (await _send(_read())).body
	assert_eq(body, {"streak": 0.0, "claimedToday": false, "nextReward": null})


func test_can_be_put_at_any_streak() -> void:
	await _play_with({"days": DAYS})
	server.set_streak(6)

	assert_eq(await _status(), [6.0, false, {}])


## Signs in on a server whose pack has this ladder, or none.
func _play_with(ladder: Variant) -> void:
	var kinds := {
		"resources": [{"id": "food", "defaultStorage": 100}],
		"buildings": [{"id": "hall", "levels": [{"buildSeconds": 1}]}],
		"signIn": ladder,
	}
	client.sign_out()
	server = FourXFakeServer.new(PackInMemory.new(kinds), clock)
	line.switch_to(server)
	await client.sign_in()


func _claim() -> FourXConnection.Request:
	return RequestScript.action(_path())


func _claim_resources() -> Dictionary:
	return (await _send(_claim())).body.resources


func _read() -> FourXConnection.Request:
	return RequestScript.read(_path())


func _path() -> String:
	return "/bases/%s/sign-in" % sessions.find_session("line").base_id


## Over the client's courier, which gets a new token when a day has passed.
func _send(request: FourXConnection.Request) -> Answer:
	return await client._courier.deliver(request)


## The streak, whether today's is claimed, and the resources of the next reward.
func _status() -> Array:
	var body := (await _send(_read())).body
	return [body.streak, body.claimedToday, body.nextReward.reward.resources]
