extends "scenario_test.gd"
## Members of an alliance who help each other to build. They play with a pack of their own, because
## the others have no such help. Let no two upgrades of one scenario end at the same moment: the
## engine sorts those by ids that are random.

const SECONDS_PER_HELP := 30
const SECONDS_UNTIL_SEEN := 30

var ada: OtherPlayer
var bob: OtherPlayer
var _others: Array[OtherPlayer] = []


func pack_folder() -> String:
	return "res://tests/content_with_help"


## Ada helps, and the player's phone finds out by itself.
func test_an_upgrade_ends_sooner_with_a_help() -> void:
	await _start([])
	var hall := await _build(client, "hall")
	assert_eq(client.alliance.missing_for_build_help(hall), [])
	assert_true((await client.alliance.ask_for_help(hall)).ok)
	assert_eq(_described(client), [["hall", 0, 1, 0, false, true]])

	await _look(ada.client)
	assert_eq(_described(ada.client), [["hall", 0, 1, 0, false, false]])
	var request := ada.client.alliance.build_help()[0]
	assert_eq(ada.client.alliance.missing_for_helping(request), [])
	assert_eq(request.name, client.alliance.mine().members[0].name)
	assert_true((await ada.client.alliance.help(request)).ok)
	assert_eq(_described(ada.client), [["hall", 0, 1, 1, true, false]])
	assert_eq(ada.client.alliance.time_to_help(request), 570.0)

	assert_eq(client.time_left(hall), 600.0)
	await pass_time(SECONDS_UNTIL_SEEN)
	assert_eq(client.time_left(hall), 540.0)
	await pass_time(539.999)
	assert_eq(finished(), [])
	await pass_time(0.001)
	assert_eq(finished(), ["hall 1"])
	assert_eq(client.level_of("hall"), 1)


func test_as_many_can_help_as_the_pack_says() -> void:
	await _start(["bob", "cleo"])
	var hall := await _build(client, "hall")
	await client.alliance.ask_for_help(hall)
	var cleo := _others[2]
	for player: OtherPlayer in [ada, bob, cleo]:
		await _look(player.client)
	var request := ada.client.alliance.build_help()[0]
	await _expect_refusal_to_help(client, client.alliance.build_help()[0], "BUILD_HELP_SELF")
	assert_true((await ada.client.alliance.help(request)).ok)
	await _expect_refusal_to_help(ada.client, request, "BUILD_HELP_ALREADY_GIVEN")
	assert_true((await bob.client.alliance.help(request)).ok)

	# Cleo's list is from before that.
	assert_eq(cleo.client.alliance.missing_for_helping(request), [])
	assert_eq((await cleo.client.alliance.help(request)).reason, "BUILD_HELP_LIMIT_REACHED")
	await _expect_refusal_to_help(cleo.client, request, "BUILD_HELP_LIMIT_REACHED")
	await _expect_refusal_to_help(ada.client, request, "BUILD_HELP_ALREADY_GIVEN")
	await pass_time(SECONDS_UNTIL_SEEN)
	assert_eq(client.time_left(hall), 510.0)


func test_refuses_to_ask_in_the_engines_order() -> void:
	await client.sign_in()
	var hall := await _build(client, "hall")
	await _expect_refusal_to_ask(client, hall, "NOT_IN_ALLIANCE")
	var nothing := FourXHelpRequest.new()
	nothing.id = "12345678-1234-4123-8123-123456789abc"
	await _expect_refusal_to_help(client, nothing, "NOT_IN_ALLIANCE")
	await client.alliance.found("The Hall")
	await _look(client)
	await _expect_refusal_to_help(client, nothing, "UNKNOWN_BUILD_HELP_REQUEST")

	for wrong: FourXBuild in [
		FourXBuild.new("", 0, "castle in the air", 0, 1),
		FourXBuild.new("", 0, "hall", 0, 2),
		FourXBuild.new("", 0, "shed", 0, 1),
		FourXBuild.new("", 0, "hut", 1, 1),
	]:
		await _expect_refusal_to_ask(client, wrong, "UNKNOWN_ACTIVE_UPGRADE")
	await _expect_refusal_to_ask(client, FourXBuild.new("", 0, "hall", 1, 1), "UNKNOWN_SLOT")
	assert_true((await client.alliance.ask_for_help(hall)).ok)
	await _expect_refusal_to_ask(client, hall, "BUILD_HELP_ALREADY_REQUESTED")
	await pass_time(600)
	await _expect_refusal_to_ask(client, hall, "UNKNOWN_ACTIVE_UPGRADE")


func test_a_help_can_end_an_upgrade_at_once() -> void:
	await _start([])
	var shed := await _build(client, "shed")
	await client.alliance.ask_for_help(shed)
	await pass_time(20)
	await _look(ada.client)
	var request := ada.client.alliance.build_help()[0]
	assert_true((await ada.client.alliance.help(request)).ok)
	assert_eq(_described(ada.client), [])
	assert_eq((await ada.client.alliance.help(request)).reason, "UNKNOWN_BUILD_HELP_REQUEST")

	assert_eq(finished(), [])
	await pass_time(10)
	assert_eq(finished(), ["shed 1"])
	await pass_time(60)
	assert_eq(finished(), ["shed 1"], "once")


## Levels, a research and a perk of the player who builds. Ada's don't count.
func test_what_the_builder_has_adds_to_a_help() -> void:
	await _start([])
	for player: FourXClient in [client, ada.client]:
		assert_true((await player.daily_reward.claim()).ok)
	for order: Callable in [
		client.upgrade.bind("workshop"),
		client.upgrade.bind("workshop"),
		client.upgrade.bind("workshop", 1),
		client.research.bind("teamwork"),
		client.use_item.bind("horn"),
		ada.client.upgrade.bind("workshop"),
	]:
		var result: FourXResult = await order.call()
		assert_true(result.ok, result.reason)
		await pass_time(1)
	var hall := await _build(client, "hall")
	await client.alliance.ask_for_help(hall)
	await _look(ada.client)
	await ada.client.alliance.help(ada.client.alliance.build_help()[0])
	await pass_time(SECONDS_UNTIL_SEEN)
	# 30 and 15 and 10 and 5 and 7.
	assert_eq(client.time_left(hall), 600.0 - SECONDS_UNTIL_SEEN - 67)


## Each slot of a building is an upgrade of its own.
func test_two_upgrades_side_by_side() -> void:
	await _start([])
	var first := await _build(client, "hut")
	await pass_time(1)
	assert_true((await client.upgrade("hut", 1)).ok)
	var second := client.builds()[1]
	await client.alliance.ask_for_help(second)
	await client.alliance.ask_for_help(first)
	await _look(ada.client)
	assert_eq(
		_described(ada.client), [["hut", 0, 1, 0, false, false], ["hut", 1, 1, 0, false, false]]
	)
	await ada.client.alliance.help(ada.client.alliance.build_help()[1])
	# It ends first now.
	assert_eq(
		_described(ada.client), [["hut", 1, 1, 1, true, false], ["hut", 0, 1, 0, false, false]]
	)
	await pass_time(SECONDS_UNTIL_SEEN)
	assert_eq([client.time_left(first), client.time_left(second)], [69.0, 40.0])


func test_leaving_ends_a_request_and_keeps_the_helps() -> void:
	await _start(["bob"])
	var hall := await _build(ada.client, "hall")
	await ada.client.alliance.ask_for_help(hall)
	await _look(bob.client)
	var request := bob.client.alliance.build_help()[0]
	assert_true((await bob.client.alliance.help(request)).ok)
	assert_true((await ada.client.alliance.leave()).ok)
	await _look_later(client)
	assert_eq(_described(client), [])
	assert_eq((await bob.client.alliance.help(request)).reason, "UNKNOWN_BUILD_HELP_REQUEST")

	# Back in it, she can ask again, and one more can help.
	await let_into_alliance(ada, client)
	await _look_later(ada.client)
	assert_eq(ada.client.alliance.missing_for_build_help(hall), [])
	assert_true((await ada.client.alliance.ask_for_help(hall)).ok)
	assert_eq(_described(ada.client), [["hall", 0, 1, 1, false, true]])
	await _look_later(bob.client)
	var again := bob.client.alliance.build_help()[0]
	assert_ne(again.id, request.id)
	await _expect_refusal_to_help(bob.client, again, "BUILD_HELP_ALREADY_GIVEN")
	await _look_later(client)
	assert_true((await client.alliance.help(client.alliance.build_help()[0])).ok)
	assert_eq(client.alliance.build_help()[0].help_count, 2)


## An item brings the end forward as well, and the list has the same end.
func test_a_speed_up_beside_a_help() -> void:
	await _start([])
	assert_true((await client.daily_reward.claim()).ok)
	var hall := await _build(client, "hall")
	await client.alliance.ask_for_help(hall)
	await _look(ada.client)
	await ada.client.alliance.help(ada.client.alliance.build_help()[0])
	assert_true((await client.use_item("speed-up", 2, client.builds()[0])).ok)
	assert_eq(client.time_left(hall), 450.0)
	assert_eq(client.alliance.time_to_help(client.alliance.build_help()[0]), 450.0)
	assert_true((await client.use_item("speed-up", 8, client.builds()[0])).ok)
	assert_eq(finished(), ["hall 1"])
	assert_eq(_described(client), [])
	await _look_later(ada.client)
	assert_eq(_described(ada.client), [])


func test_a_player_who_comes_back_still_waits_for_help() -> void:
	await _start([])
	var hall := await _build(client, "hall")
	await client.alliance.ask_for_help(hall)
	restart()
	await client.sign_in()
	await pass_time(0)
	await _look(ada.client)
	await ada.client.alliance.help(ada.client.alliance.build_help()[0])
	await pass_time(SECONDS_UNTIL_SEEN)
	assert_eq(client.time_left(client.builds()[0]), 540.0)


func test_no_lost_answer_asks_or_helps_twice() -> void:
	await _start([])
	var hall := await _build(client, "hall")
	line.lost_answers = 1
	start(client.alliance.ask_for_help.bind(hall))
	await pass_time(5)
	assert_true(results[-1].ok, results[-1].reason)
	await _look(ada.client)
	var request := ada.client.alliance.build_help()[0]
	ada.line.lost_answers = 2
	start(ada.client.alliance.help.bind(request))
	await pass_time(10)
	assert_true(results[-1].ok, results[-1].reason)
	assert_eq(_described(ada.client), [["hall", 0, 1, 1, true, false]])
	assert_eq(ada.client.alliance.time_to_help(request), 555.0)


## The player leads an alliance with Ada in it, and with as many more as `names` has.
func _start(names: Array[String]) -> void:
	await client.sign_in()
	assert_true((await client.alliance.found("The Hall")).ok)
	_others = []
	for index: int in names.size() + 1:
		await pass_time(1)
		var other := join()
		await other.client.sign_in()
		await let_into_alliance(other, client)
		_others.append(other)
	ada = _others[0]
	bob = _others[1] if _others.size() > 1 else null
	for other: OtherPlayer in _others:
		await _look_later(other.client)


func _build(player: FourXClient, building_id: String) -> FourXBuild:
	assert_true((await player.upgrade(building_id)).ok)
	return player.builds()[-1]


## Long enough for the client to look for what others did.
func _look_later(player: FourXClient) -> void:
	await pass_time(SECONDS_UNTIL_SEEN)
	player.alliance.is_known()
	await pass_time(0)
	await _look(player)


## Reads it whatever the client knows, like after a sleep.
func _look(player: FourXClient) -> void:
	player.notification(NOTIFICATION_APPLICATION_RESUMED)
	player.alliance.build_help()
	await pass_time(0)


## The building, the slot, the level, how often it got help, whether the player helped, and whether
## it is their own.
func _described(player: FourXClient) -> Array:
	return player.alliance.build_help().map(
		func(request: FourXHelpRequest) -> Array:
			return [
				request.building_id,
				request.slot,
				request.level,
				request.help_count,
				request.is_helped,
				request.is_own
			]
	)


## The server refuses for the first thing that the client said was missing.
func _expect_refusal_to_ask(player: FourXClient, build: FourXBuild, reason: String) -> void:
	var missing := player.alliance.missing_for_build_help(build)
	var result := await player.alliance.ask_for_help(build)
	assert_eq([result.reason, reasons(missing).slice(0, 1)], [reason, [reason]])


func _expect_refusal_to_help(
	player: FourXClient, request: FourXHelpRequest, reason: String
) -> void:
	var missing := player.alliance.missing_for_helping(request)
	var result := await player.alliance.help(request)
	assert_eq([result.reason, reasons(missing).slice(0, 1)], [reason, [reason]])
