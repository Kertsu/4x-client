extends "support/live_pack_test.gd"
## A new pack turns build help on or off while the player builds, or changes how many can help.

const LIST := "/alliance/build-help"
const HELP_SECONDS := 30
const BUILD_SECONDS := 3600

var alliance: FourXAlliances
## A member of the player's alliance.
var ada: OtherPlayer


## The player leads an alliance with Ada in it, and builds barracks.
func before_each() -> void:
	await super()
	alliance = client.alliance
	assert_true((await alliance.found("The Hall", "HALL")).ok)
	server.add_build("barracks", BUILD_SECONDS)
	ada = add_player(server)
	await ada.client.sign_in()
	server.set_alliance(ada.sessions.find_session("line").base_id, alliance.mine().id)
	_look_at_base()
	line.sent.clear()


func test_a_pack_can_bring_build_help() -> void:
	assert_eq(alliance.most_helps(), 0)
	assert_eq(reasons(alliance.missing_for_build_help(_build())), ["ALLIANCE_BUILD_HELP_DISABLED"])
	clock.advance(60)
	assert_eq(line.sent_to(LIST), [])

	_change_to(_pack_with_helps(1))
	assert_eq([alliance.most_helps(), alliance.seconds_per_help()], [1, HELP_SECONDS])
	assert_eq(alliance.missing_for_build_help(_build()), [])
	assert_true((await alliance.ask_for_help(_build())).ok)
	assert_eq(alliance.build_help().size(), 1)


## Nobody asks for the list here. The client has to go on looking by itself.
func test_a_help_after_another_pack_is_noticed() -> void:
	_change_to(_pack_with_helps(2))
	assert_true((await alliance.ask_for_help(_build())).ok)
	var request := alliance.build_help()[0]
	_change_to(_pack_with_helps(3))
	var left := client.time_left(_build())
	assert_true((await ada.client.alliance.help(request)).ok)

	clock.advance(40)
	assert_almost_eq(client.time_left(_build()), left - 40 - HELP_SECONDS, 1.0)


## One could help, and that one has. So nothing was looked at any more.
func test_more_can_help_after_another_pack() -> void:
	_change_to(_pack_with_helps(1))
	assert_true((await alliance.ask_for_help(_build())).ok)
	assert_true((await ada.client.alliance.help(alliance.build_help()[0])).ok)
	clock.advance(40)
	line.sent.clear()
	clock.advance(300)
	assert_eq(line.sent_to(LIST), [])

	_change_to(_pack_with_helps(2))
	assert_eq(alliance.most_helps(), 2)
	clock.advance(100)
	assert_between(line.sent_to(LIST).size(), 3, 5)

	_change_to(_pack_with_helps(1, HELP_SECONDS + 1))
	line.sent.clear()
	clock.advance(300)
	assert_lt(line.sent_to(LIST).size(), 2)


func test_a_pack_can_end_build_help() -> void:
	_change_to(_pack_with_helps(2))
	assert_true((await alliance.ask_for_help(_build())).ok)
	assert_eq(alliance.build_help().size(), 1)

	_change_to(_pack(70))
	line.sent.clear()
	for step: int in 100:
		assert_eq(alliance.build_help(), [])
		clock.advance(1)
	assert_false(alliance.is_build_help_known())
	assert_eq([alliance.most_helps(), alliance.seconds_per_help()], [0, 0])
	assert_eq(reasons(alliance.missing_for_build_help(_build())), ["ALLIANCE_BUILD_HELP_DISABLED"])
	assert_eq(line.sent_to(LIST), [])


func _build() -> FourXBuild:
	return client.builds()[0]


func _look_at_base() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)


func _change_to(newer: ChangedPack) -> void:
	var changes := prices.size()
	server.update_pack(newer)
	_look_at_base()
	assert_eq(prices.size(), changes + 1)


func _pack_with_helps(most_helps: int, seconds: int = HELP_SECONDS) -> ChangedPack:
	var base: Dictionary = old_pack.content_of("base.json")
	base.allianceBuildHelp = {"secondsPerHelp": seconds, "maxHelpers": most_helps}
	return ChangedPack.new(PACK_FOLDER, {"base.json": base})
