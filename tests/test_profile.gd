extends "support/client_test.gd"
## The profile: asking, changing it, what unlocks something, and being right on the map too.

const PackInMemory := preload("support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_BETWEEN_NAMES := 90

var profile: FourXProfile
var results: Array[FourXResult]


func before_each() -> void:
	super()
	results = []
	profile = client.profile
	profile.changed.connect(_note.bind("profile"))
	server.set_level("storehouse", 1)
	server.set_items("name-tag", 5)
	server.set_items("plain-picture", 2)
	server.set_items("laurel-frame", 1)
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_knows_only_the_pack_until_the_server_has_answered() -> void:
	assert_false(profile.is_known())
	assert_eq(
		[profile.name(), profile.avatar(), profile.frame(), profile.motto()], ["", "", "", ""]
	)
	assert_eq(profile.avatar_ids(), ["plain", "first", "second"])
	assert_eq(profile.frame_ids(), ["border", "laurel"])
	assert_true(profile.is_avatar_unlocked("first"))
	assert_false(profile.is_avatar_unlocked("plain"))
	assert_true(profile.is_frame_unlocked("border"))
	assert_eq(profile.rename_cost().resources, {"wood": 25})
	assert_eq(profile.rename_cost().items, {"name-tag": 1})
	assert_eq(news, [])

	clock.advance(0)
	assert_eq(news, ["profile", "profile"])
	assert_true(profile.is_known())
	assert_string_starts_with(profile.name(), "Base-")
	assert_eq(profile.avatar(), "first")


func test_what_a_game_does_with_the_lists_changes_nothing() -> void:
	profile.avatar_ids().clear()
	profile.frame_ids().clear()

	assert_eq([profile.avatar_ids().size(), profile.frame_ids().size()], [3, 2])


## Only the player's own changes make it old, so other orders cost no reads.
func test_other_orders_do_not_read_it_again() -> void:
	_look()
	line.sent.clear()
	await client.upgrade("farm")
	await client.use_item("permit")
	await client.daily_reward.claim()
	clock.advance(1000)
	_look()

	assert_eq(line.sent_to("/profile").size() + line.sent_to("/unlocks").size(), 0)


func test_the_base_has_paid_when_the_result_comes() -> void:
	_look()
	line.sent.clear()
	line.seconds_back = 1
	_start(profile.rename.bind("Rex"))
	clock.advance(3.9)
	assert_eq(results, [])
	clock.advance(0.1)

	assert_true(results[0].ok)
	assert_eq(profile.name(), "Rex")
	assert_eq(client.amount_of("wood"), 275)
	assert_eq(client.items_of("name-tag"), 4)
	assert_eq([line.sent[0].method, line.sent.size()], ["PATCH", 4])


func test_no_lost_answer_renames_twice() -> void:
	_look()
	line.lost_answers = 2
	_start(profile.rename.bind("Rex"))
	clock.advance(5)

	assert_true(results[0].ok)
	var sent := line.sent.filter(
		func(request: RequestScript) -> bool: return request.method == RequestScript.PATCH
	)
	assert_eq(sent.size(), 3)
	assert_eq([sent[1].key, sent[2].key], [sent[0].key, sent[0].key])
	assert_eq(client.items_of("name-tag"), 4)


func test_a_name_that_came_through_without_an_answer_shows_up_later() -> void:
	_look()
	line.lost_answers = 1
	_start(profile.rename.bind("Rex"))
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_string_starts_with(profile.name(), "Base-")

	line.is_cut = false
	clock.advance(16)
	assert_eq(profile.name(), "Rex")
	assert_eq(client.items_of("name-tag"), 4)
	assert_eq(_missing("Max"), [], "how long the wait is, the client doesn't know")
	assert_eq((await profile.rename("Max")).reason, "RENAME_COOLDOWN")


func test_counts_down_to_the_next_name() -> void:
	_look()
	await profile.rename("Rex")
	assert_eq(_missing("Max"), ["RENAME_COOLDOWN"])
	assert_eq(profile.missing_for_rename("Max")[0].needed, SECONDS_BETWEEN_NAMES)
	assert_eq(_missing(" Rex "), [])
	clock.advance(SECONDS_BETWEEN_NAMES - 0.5)
	assert_eq(profile.missing_for_rename("Max")[0].needed, 1)
	clock.advance(0.5)

	assert_eq(_missing("Max"), [])
	assert_true((await profile.rename("Max")).ok)


## So that the client never says that it is over before the server does.
func test_the_wait_starts_when_the_answer_is_in() -> void:
	_look()
	line.seconds_back = 2
	_start(profile.rename.bind("Rex"))
	clock.advance(10)
	line.seconds_back = 0
	assert_true(results[0].ok)
	# The answer took 2 of the 10 seconds, and the reads after it don't count.
	assert_eq(profile.missing_for_rename("Max")[0].needed, SECONDS_BETWEEN_NAMES - 8)


func test_an_unchanged_or_refused_name_starts_no_wait() -> void:
	_look()
	assert_true((await profile.rename(" %s " % profile.name())).ok)
	assert_eq(_missing("Max"), [])
	server.add_player("Rex")
	assert_eq((await profile.rename("rex")).reason, "NAME_TAKEN")
	assert_eq(_missing("Max"), [])
	assert_eq(client.items_of("name-tag"), 5)


## It could have been the name the player had, and that starts no wait.
func test_the_wait_is_not_known_when_the_name_was_not() -> void:
	server._profiles._profiles[sessions.find_session("line").base_id].name = "Rex"
	assert_true((await profile.rename("Rex")).ok)
	assert_eq(_missing("Max"), [])

	assert_true((await profile.rename("Max")).ok)
	assert_eq(_missing("Tom"), ["RENAME_COOLDOWN"])


func test_the_wait_does_not_start_again_with_a_second_tap() -> void:
	_look()
	line.lost_answers = 1
	_start(profile.rename.bind("Rex"))
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	_start(profile.rename.bind("Rex"))
	line.is_cut = false
	clock.advance(16)
	assert_true(results[1].ok)

	assert_eq(_missing("Max"), [], "it is for the server to say")


func test_tells_that_there_is_a_wait() -> void:
	_look()
	var told: Array[Array] = []
	profile.changed.connect(func() -> void: told.append(_missing("Max")))
	await profile.rename("Rex")

	assert_has(told[-1], "RENAME_COOLDOWN")


## Until the client knows the name, it doesn't know that it is another one either.
func test_an_empty_name_is_never_fine() -> void:
	assert_eq(_missing(""), ["INVALID_NAME"])
	_look()
	assert_eq(_missing(" "), ["INVALID_NAME"])


func test_the_wait_belongs_to_the_player_who_has_left() -> void:
	_look()
	await profile.rename("Rex")
	assert_eq(_missing("Max"), ["RENAME_COOLDOWN"])
	client.sign_out()
	assert_eq(profile.name(), "")
	server.set_level("storehouse", 1)
	await client.sign_in()
	server.set_level("storehouse", 1)
	server.set_items("name-tag", 5)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()

	assert_eq(_missing("Max"), [])


func test_an_unlocked_picture_is_there_with_the_result() -> void:
	_look()
	line.sent.clear()
	news.clear()
	assert_true((await client.use_item("plain-picture")).ok)
	assert_true(profile.is_avatar_unlocked("plain"))
	assert_eq(news, ["changed", "profile"])
	assert_eq(_missing_for_item("plain-picture"), ["ALREADY_UNLOCKED"])
	assert_eq(line.sent.size(), 1, "nothing has to be read for it")

	assert_false(profile.is_frame_unlocked("laurel"))
	assert_true((await client.use_item("laurel-frame")).ok)
	assert_true(profile.is_frame_unlocked("laurel"))
	assert_eq(_missing_for_item("laurel-frame"), ["ALREADY_UNLOCKED", "INSUFFICIENT_ITEMS"])


func test_an_unlocked_picture_is_there_although_nobody_has_asked_before() -> void:
	await client.use_item("plain-picture")
	line.is_cut = true

	assert_true(profile.is_avatar_unlocked("plain"))


## Until the server has said it, the client leaves it to the server.
func test_an_item_makes_the_client_ask_what_is_unlocked() -> void:
	await client.use_item("plain-picture")
	restart()
	await client.sign_in()
	line.sent.clear()
	assert_eq(_missing_for_item("food-crate"), ["INSUFFICIENT_ITEMS"])
	clock.advance(0)
	assert_eq(line.sent.size(), 0)

	assert_eq(_missing_for_item("plain-picture"), [])
	assert_eq((await client.use_item("plain-picture")).reason, "ALREADY_UNLOCKED")
	clock.advance(0)
	assert_eq(_missing_for_item("plain-picture"), ["ALREADY_UNLOCKED"])
	assert_eq(client.items_of("plain-picture"), 1)


func test_an_item_that_worked_without_an_answer_shows_up_later() -> void:
	_look()
	line.lost_answers = 1
	_start(client.use_item.bind("plain-picture"))
	line.is_cut = true
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	assert_false(profile.is_avatar_unlocked("plain"))

	line.is_cut = false
	clock.advance(16)
	_look()
	assert_true(profile.is_avatar_unlocked("plain"))


func test_what_is_unlocked_belongs_to_the_player_who_has_left() -> void:
	await client.use_item("plain-picture")
	await client.use_item("laurel-frame")
	client.sign_out()
	assert_false(profile.is_avatar_unlocked("plain"))
	await client.sign_in()
	_look()

	assert_false(profile.is_avatar_unlocked("plain"))
	assert_false(profile.is_frame_unlocked("laurel"))


## A game can sign out as soon as it hears of the change, before the order gives its result.
func test_an_unlock_is_not_left_to_the_next_player() -> void:
	_look()
	client.base_changed.connect(client.sign_out, CONNECT_ONE_SHOT)
	assert_true((await client.use_item("plain-picture")).ok)
	assert_false(client.is_signed_in())
	await client.sign_in()
	_look()

	assert_false(profile.is_avatar_unlocked("plain"))


func test_a_wait_is_not_left_to_the_next_player() -> void:
	_look()
	profile.changed.connect(_change_player, CONNECT_ONE_SHOT)
	assert_true((await profile.rename("Rex")).ok)
	_look()

	assert_ne(profile.name(), "Rex")
	assert_does_not_have(_missing("Max"), "RENAME_COOLDOWN")


func test_a_second_tap_does_not_make_the_wait_longer() -> void:
	_look()
	line.seconds_back = 2
	_start(profile.rename.bind("Rex"))
	_start(profile.rename.bind("Rex"))
	clock.advance(30)
	line.seconds_back = 0
	assert_true(results[0].ok and results[1].ok)

	# The first answer took 2 of the 30 seconds.
	assert_eq(profile.missing_for_rename("Max")[0].needed, SECONDS_BETWEEN_NAMES - 28)


## The client's wait can end a little after the server's, when answers got lost.
func test_a_name_the_server_takes_early_starts_the_next_wait() -> void:
	_look()
	line.lost_answers = 3
	_start(profile.rename.bind("Rex"))
	clock.advance(SECONDS_BETWEEN_NAMES)
	assert_eq(_missing("Max"), ["RENAME_COOLDOWN"])
	assert_true((await profile.rename("Max")).ok)

	assert_eq(profile.missing_for_rename("Tom")[0].needed, SECONDS_BETWEEN_NAMES)


func test_a_freed_client_leaves_nothing_behind() -> void:
	_look()
	await client.use_item("plain-picture")
	await profile.rename("Rex")
	var held := _hold_weakly()
	profile = null
	client.free()

	for each: WeakRef in held:
		assert_true(each.get_ref() == null)


## The piece with the base would be good for 10 seconds.
func test_the_map_is_old_after_a_change() -> void:
	client.map.is_known()
	clock.advance(1)
	await profile.set_avatar("second")
	client.map.is_known()
	clock.advance(0.5)

	assert_eq(client.map.bases_in(client.map.home())[0].avatar, "second")


func test_sees_a_name_that_an_operator_has_reset_with_its_next_read() -> void:
	_look()
	server._profiles._profiles[sessions.find_session("line").base_id].name = "Base-1"
	_look()
	assert_ne(profile.name(), "Base-1")

	let_phone_sleep(60)
	_look()
	assert_eq(profile.name(), "Base-1")


func test_shows_what_the_fake_server_puts_on() -> void:
	line.has_doorbell = true
	server.set_profile(sessions.find_session("line").base_id, "plain", "laurel", "Hello!")
	_look()

	assert_eq([profile.avatar(), profile.frame(), profile.motto()], ["plain", "laurel", "Hello!"])
	assert_true(profile.is_avatar_unlocked("plain") and profile.is_frame_unlocked("laurel"))


func test_passes_on_any_refusal() -> void:
	server.refuse_next_order("A_CODE_FROM_A_NEWER_ENGINE")
	var result := await profile.rename("Rex")

	assert_eq(result.reason, "A_CODE_FROM_A_NEWER_ENGINE")
	assert_eq(result.message, "refused on request")


func test_needs_a_player() -> void:
	client.sign_out()
	line.sent.clear()

	assert_eq(_missing("Rex"), [FourXResult.NOT_SIGNED_IN])
	for order: Callable in [
		profile.rename, profile.set_avatar, profile.set_frame, profile.set_motto
	]:
		var result: FourXResult = await order.call("first")
		assert_eq(result.reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(line.sent.size(), 0)


func test_a_pack_without_a_profile_has_what_the_engine_has() -> void:
	var pack := PackInMemory.new({"resources": [], "buildings": []})
	var made := FourXClient.new(FourXFakeServer.new(pack, clock), pack, SessionMemory.new(), clock)
	add_child_autofree(made)
	await made.sign_in()
	made.profile.is_known()
	clock.advance(0)

	assert_eq([made.profile.avatar_ids(), made.profile.frame_ids()], [["default"], []])
	assert_eq(made.profile.avatar(), "default")
	assert_eq((await made.profile.set_motto("Hi")).reason, "MOTTO_NOT_ALLOWED")
	assert_true((await made.profile.set_motto("")).ok)
	assert_eq((await made.profile.rename("Rex")).reason, "RENAME_NOT_ALLOWED")


func _change_player() -> void:
	client.sign_out()
	@warning_ignore("missing_await")
	client.sign_in()


## In a function of its own, because a test holds what it has named until it ends.
func _hold_weakly() -> Array[WeakRef]:
	return [weakref(client.profile), weakref(client.profile._wardrobe)]


func _look() -> void:
	profile.is_known()
	clock.advance(0)
	clock.advance(0)


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _missing(new_name: String) -> Array[String]:
	return reasons(profile.missing_for_rename(new_name))


func _missing_for_item(item_id: String) -> Array[String]:
	return reasons(client.missing_for_item(item_id))
