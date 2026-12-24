extends "../support/client_test.gd"
## The VIP points of the fake server and the daily reward for them, asked without what the client
## makes of them.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const FakeBase := preload("res://addons/4x_client/fake/fake_base.gd")
const FakeVip := preload("res://addons/4x_client/fake/fake_vip.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_PER_HOUR := 3600
const SECONDS_PER_DAY := 24 * SECONDS_PER_HOUR

const LEVELS := [
	{"points": 0, "grants": {"marches": 1}},
	{"points": 10, "grants": {"rename": 1}},
	{"points": 20},
	{"points": 30, "grants": {"marches": 2}},
]
const GIVING := [
	{"points": 0},
	{"points": 10, "dailyReward": {"items": {"medal": 1}}},
	{"points": 20, "dailyReward": {"resources": {"food": 5}}},
]


func test_says_what_the_level_gives_and_the_next_one_needs() -> void:
	await _play_with({"levels": LEVELS})
	assert_eq(await _standing(), [0.0, 0.0, 10.0, {"marches": 1.0}])
	server.set_vip_level(1, 9)
	assert_eq(await _standing(), [1.0, 19.0, 20.0, {"rename": 1.0}])
	server.set_vip_level(3)
	assert_eq(await _standing(), [3.0, 30.0, null, {"marches": 2.0}])


func test_only_the_current_level_counts() -> void:
	await _play_with({"levels": LEVELS})
	assert_eq(await _march_limit(), 2.0)
	server.set_vip_level(2)
	assert_eq(await _march_limit(), 1.0)
	server.set_vip_level(3)
	assert_eq(await _march_limit(), 3.0)


func test_a_purchase_gives_its_rate_times_the_price() -> void:
	await _play_with({"levels": LEVELS, "pointsPerPremiumSpent": {"gems": 3}})
	await _buy("for-gems")
	assert_eq(await _points(), 6.0)
	await _buy("for-food")
	assert_eq(await _points(), 6.0)


func test_a_purchase_gives_nothing_without_a_rate() -> void:
	await _play_with({"levels": LEVELS})
	await _buy("for-gems")

	assert_eq(await _points(), 0.0)


func test_a_purchase_that_is_sent_again_gives_points_once() -> void:
	await _play_with({"levels": LEVELS, "pointsPerPremiumSpent": {"gems": 3}})
	var purchase := RequestScript.action(_path("/store/for-gems/purchase"), null)
	await _send(purchase)
	await _send(purchase)

	assert_eq(await _points(), 6.0)


func test_every_item_that_is_used_gives_points() -> void:
	await _play_with({"levels": LEVELS})
	server.set_items("medal", 9)
	await _use_medals(4)
	assert_eq(await _standing(), [2.0, 20.0, 30.0, {}])


## A pack that has items for it all the same.
func test_without_vip_nothing_gives_points() -> void:
	await _play_with(null)
	server.set_items("medal", 1)
	assert_true((await _use_medals(1)).is_ok())

	assert_eq(await _standing(), [0.0, 0.0, null, {}])


## The quest counts the level itself, so two steps up would count as 1 + 3.
func test_a_quest_counts_a_jump_once_with_the_level_it_ends_at() -> void:
	await _play_with({"levels": LEVELS})
	server.set_items("medal", 9)
	await _use_medals(1)
	assert_eq(await _progress(), 0.0)
	await _use_medals(5)
	assert_eq(await _progress(), 3.0)
	await _use_medals(3)
	assert_eq(await _progress(), 3.0)


## It is a state to look at, and nobody has reached anything.
func test_a_level_that_was_set_counts_for_nothing() -> void:
	await _play_with({"levels": LEVELS})
	server.set_vip_level(3)

	assert_eq(await _progress(), 0.0)


func test_a_daily_reward_can_be_claimed_once_a_day() -> void:
	await _play_with({"levels": GIVING})
	server.set_vip_level(1)
	assert_false(await _is_claimed())
	var first := await _claim()
	assert_eq([first.status, first.body.items], [200, {"medal": 1.0}])
	assert_true(await _is_claimed())
	assert_eq(await _refusal(), [409, "ALREADY_CLAIMED"])

	clock.advance(SECONDS_PER_DAY)
	assert_false(await _is_claimed())
	assert_eq([(await _claim()).body.items], [{"medal": 2.0}])


## The tests start at midnight, and the pack's day at 4.
func test_a_day_ends_when_the_pack_says() -> void:
	await _play_with({"levels": GIVING})
	server.set_vip_level(1)
	clock.advance(4 * SECONDS_PER_HOUR - 1)
	await _claim()
	assert_true(await _is_claimed())
	clock.advance(1)
	assert_false(await _is_claimed())


## Whether today's was claimed counts before what the level gives.
func test_another_level_does_not_give_another_one_that_day() -> void:
	await _play_with({"levels": GIVING})
	assert_eq(await _refusal(), [404, "NO_VIP_DAILY_REWARD"])
	server.set_vip_level(1)
	assert_true((await _claim()).is_ok())
	for level: int in [0, 2]:
		server.set_vip_level(level)
		assert_eq(await _refusal(), [409, "ALREADY_CLAIMED"])


## Another server of the same game can have a clock that is ahead.
func test_a_claim_from_the_next_day_counts_as_todays() -> void:
	var pack := Pack.new(_pack_with({"levels": GIVING}))
	var base := FakeBase.prepared(pack, null)
	base.vip_points = 10
	base.vip_claimed_ms = (9 * SECONDS_PER_DAY + 4 * SECONDS_PER_HOUR) * 1000
	assert_eq(FakeVip.problem(pack, base, base.vip_claimed_ms - 1), "ALREADY_CLAIMED")
	assert_eq(FakeVip.problem(pack, base, base.vip_claimed_ms + SECONDS_PER_DAY * 1000), "")


func test_a_claim_that_is_sent_again_gives_once() -> void:
	await _play_with({"levels": GIVING})
	server.set_vip_level(1)
	var claim := RequestScript.action(_path("/vip/daily"))
	await _send(claim)
	clock.advance(SECONDS_PER_DAY)
	var again := await _send(claim)

	assert_eq([again.status, again.body.items], [200, {"medal": 1.0}])
	assert_false(await _is_claimed())


## Nine is all that the store takes.
func test_a_claim_is_reported_with_what_came_in() -> void:
	await _play_with({"levels": GIVING})
	server.set_vip_level(2)
	server.set_amount("food", 6)
	await _claim()

	var reports: Array = (await _view("/reports")).reports
	assert_eq(reports.size(), 1)
	assert_eq([reports[0].type, reports[0].payload.level], ["vip.dailyClaimed", 2.0])
	assert_eq([reports[0].payload.reward], [{"resources": {"food": 3.0}, "items": {}}])


func test_a_quest_counts_a_claim_with_its_level() -> void:
	await _play_with({"levels": GIVING}, "vip.dailyClaimed")
	server.set_vip_level(2)
	await _claim()
	await _claim()

	assert_eq(await _progress(), 2.0)


func test_without_vip_there_is_no_daily_reward() -> void:
	await _play_with(null)
	assert_false(await _is_claimed())
	assert_eq(await _refusal(), [404, "NO_VIP_DAILY_REWARD"])


func test_every_player_has_points_of_their_own() -> void:
	await _play_with({"levels": LEVELS})
	server.set_vip_level(2)
	client.sign_out()
	await client.sign_in()

	assert_eq(await _points(), 0.0)


func _play_with(ladder: Variant, counted: String = "vip.levelUp") -> void:
	server = FourXFakeServer.new(_pack_with(ladder, counted), clock)
	line.switch_to(server)
	await client.sign_in()


## The quest gives a point for every level that a fact of the kind `counted` has.
func _pack_with(ladder: Variant, counted: String = "vip.levelUp") -> PackInMemory:
	var counts := {"on": counted, "points": {"per": "level", "points": 1}}
	var pack := {
		"time": {"dayStartsAtHourUtc": 4},
		"resources":
		[
			{"id": "food", "starting": 9, "defaultStorage": 9},
			{"id": "gems", "premium": true, "starting": 9}
		],
		"buildings": [],
		"items": [{"id": "medal", "effect": {"type": "vipPoints", "amount": 5}}],
		"store":
		[
			{"id": "for-gems", "currency": "gems", "price": 2, "reward": {}},
			{"id": "for-food", "currency": "food", "price": 2, "reward": {}},
		],
		"quests":
		{
			"quests":
			[
				{
					"id": "climb",
					"reset": "none",
					"steps": [{"count": counts, "target": 9, "reward": {}}]
				}
			]
		},
	}
	if ladder != null:
		pack["vip"] = ladder
	return PackInMemory.new(pack)


## The level, the points, what the next level needs, and what this one grants.
func _standing() -> Array:
	var view := await _view("/vip")
	return [view.level, view.points, view.nextLevelPoints, view.bonuses.grants]


func _points() -> float:
	return (await _view("/vip")).points


func _march_limit() -> float:
	return (await _view("")).marchLimit


func _progress() -> float:
	return (await _view("/quests")).quests[0].steps[0].points


func _is_claimed() -> bool:
	return (await _view("/vip")).dailyClaimed


func _claim() -> Answer:
	return await _send(RequestScript.action(_path("/vip/daily")))


## The status and the code of a claim.
func _refusal() -> Array:
	var answer := await _claim()
	return [answer.status, answer.code()]


func _use_medals(count: int) -> Answer:
	return await _send(RequestScript.action(_path("/items/medal/use"), {"count": count}))


func _buy(offer_id: String) -> void:
	var purchase := RequestScript.action(_path("/store/%s/purchase" % offer_id))
	assert_true((await _send(purchase)).is_ok())


func _view(under_the_base: String) -> Dictionary:
	return (await _send(RequestScript.read(_path(under_the_base)))).body


func _path(under_the_base: String) -> String:
	return "/bases/%s%s" % [sessions.find_session("line").base_id, under_the_base]


## Over the client's courier, which has the token.
func _send(request: FourXConnection.Request) -> Answer:
	return await client._courier.deliver(request)
