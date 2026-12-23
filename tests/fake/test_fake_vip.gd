extends "../support/client_test.gd"
## The VIP points of the fake server, asked without what the client makes of them.

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const LEVELS := [
	{"points": 0, "grants": {"marches": 1}},
	{"points": 10, "grants": {"rename": 1}},
	{"points": 20},
	{"points": 30, "grants": {"marches": 2}},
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


func test_every_player_has_points_of_their_own() -> void:
	await _play_with({"levels": LEVELS})
	server.set_vip_level(2)
	client.sign_out()
	await client.sign_in()

	assert_eq(await _points(), 0.0)


func _play_with(ladder: Variant) -> void:
	var counts := {"on": "vip.levelUp", "points": {"per": "level", "points": 1}}
	var pack := {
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
	server = FourXFakeServer.new(PackInMemory.new(pack), clock)
	line.switch_to(server)
	await client.sign_in()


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
