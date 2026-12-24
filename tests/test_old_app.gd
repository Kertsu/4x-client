extends "support/client_test.gd"
## The server's pack takes no app as old as this one any more.

const ChangedPack := preload("support/changed_pack.gd")
const Folders := preload("support/folders.gd")
const KEPT := "user://test_old_app"
const TOO_OLD := "CLIENT_UPDATE_REQUIRED"
const TOKEN_LIFE := 1000.0

## The oldest version that the client told, once for every time.
var told: Array[String]
var results: Array[FourXResult]
var is_following := false


func before_each() -> void:
	told = []
	results = []
	Folders.remove(KEPT)
	super()


func after_each() -> void:
	is_following = false
	Folders.remove(KEPT)


func pack_of_the_game() -> FourXPackFolder:
	return FourXServerPack.new(PACK_FOLDER, KEPT) if is_following else super()


func make_client() -> FourXClient:
	var made := super()
	made.app = FourXApp.new(FourXApp.ANDROID, "1.4")
	made.update_required.connect(func(min_version: String) -> void: told.append(min_version))
	return made


func test_hears_it_once_while_playing() -> void:
	await client.sign_in()
	server.add_event("busy-hands")
	_ask_everything()
	clock.advance(1)
	assert_eq(client.events.all().size(), 1)
	assert_false(client.is_update_required())
	_need_newer_app()
	assert_eq(told, ["1.5"], "a read is enough")
	assert_true(client.is_update_required())

	line.sent.clear()
	for step: int in 100:
		_ask_everything()
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(30)
	assert_eq(line.sent, [])
	assert_eq(told.size(), 1)
	assert_eq(ended, [])
	assert_false("lost" in news)


func test_a_newer_app_hears_nothing() -> void:
	client.app.version = "1.10"
	server.set_min_version(FourXApp.ANDROID, "1.9.9")
	assert_true((await client.sign_in()).ok)
	client.free()
	client = make_client()
	client.app = FourXApp.of_this_game()
	assert_true((await client.sign_in()).ok, "and neither does a computer")
	assert_eq(told, [])


## Everything on its way ends with the same reason, and the signal comes after that.
func test_orders_end_with_that_reason() -> void:
	await client.sign_in()
	server.answer_delay_seconds = 1
	client.update_required.connect(
		func(_min_version: String) -> void: news.append("%d results" % results.size())
	)
	line.sent.clear()
	for order: Callable in [client.upgrade.bind("farm"), client.quests.claim.bind("daily", 0)]:
		_start(order)
	_start(client.daily_reward.claim)
	server.set_min_version(FourXApp.ANDROID, "1.5")
	clock.advance(1)
	assert_eq(results.map(func(result: FourXResult) -> String: return result.reason), _all(3))
	assert_eq(line.sent.size(), 1)
	assert_has(news, "3 results")

	assert_eq((await client.train("guard", 1)).reason, TOO_OLD)
	assert_eq((await client.formations.set_army(0, {"guard": 1})).reason, TOO_OLD)
	assert_eq((await client.account.keep()).reason, TOO_OLD)
	assert_eq(line.sent.size(), 1)
	assert_eq(client.builds(), [])


## A server inside the game answers at once. A game can show a refusal and then the screen for the
## update, in this order.
func test_the_result_comes_before_the_signal() -> void:
	await client.sign_in()
	var order: Array[String] = []
	client.update_required.connect(func(_min_version: String) -> void: order.append("signal"))
	server.set_min_version(FourXApp.ANDROID, "1.5")
	order.append((await client.upgrade("farm")).reason)
	clock.advance(0)
	assert_eq(order, [TOO_OLD, "signal"])


## The engine looks at the app before it looks at the key of an order.
func test_an_order_may_have_run() -> void:
	await client.sign_in()
	line.lost_answers = 1
	_start(client.upgrade.bind("barracks"))
	server.set_min_version(FourXApp.ANDROID, "1.5")
	clock.advance(5)
	assert_eq(results[0].reason, TOO_OLD)
	restart()
	client.app.version = "1.5"
	await client.sign_in()
	assert_eq(client.builds().size(), 1)


## The base from before goes on by its clock, and that asks for nothing.
func test_goes_on_from_what_it_knew() -> void:
	server.set_amount("wood", 1000)
	await client.sign_in()
	assert_true((await client.upgrade("farm")).ok)
	_need_newer_app()
	line.sent.clear()
	news.clear()
	var food := client.amount_of("food")
	clock.advance(3600)
	assert_true(client.is_signed_in())
	assert_eq(finished(), ["farm 2"])
	assert_gt(client.amount_of("food"), food)
	assert_eq(line.sent, [])


func test_hears_it_while_signing_in() -> void:
	server.set_min_version(FourXApp.ANDROID, "1.5")
	assert_eq((await client.sign_in()).reason, TOO_OLD)
	assert_eq(told, [], "the result comes first, also from a server inside the game")
	clock.advance(0)
	assert_eq(told, ["1.5"])
	assert_false(client.is_signed_in())
	assert_true(sessions.has_session("line"))
	assert_eq(line.sent.size(), 1)

	# The app gets no newer while it runs, whatever the server says by now.
	server.set_min_version(FourXApp.ANDROID, "")
	assert_eq((await client.sign_in()).reason, TOO_OLD)
	assert_eq(line.sent.size(), 1)
	assert_eq(told.size(), 1)
	assert_eq(ended, [])


func test_signing_in_again_says_it_also_while_the_player_is_in() -> void:
	await client.sign_in()
	_need_newer_app()
	assert_eq((await client.sign_in()).reason, TOO_OLD)
	assert_true(client.is_signed_in())


func test_is_in_the_same_base_after_an_update() -> void:
	await client.sign_in()
	assert_true((await client.upgrade("barracks")).ok)
	server.set_min_version(FourXApp.ANDROID, "1.5")
	clock.advance(TOKEN_LIFE)
	restart()
	assert_eq((await client.sign_in()).reason, TOO_OLD)
	clock.advance(0)
	assert_eq(told, ["1.5", "1.5"], "a new client asks the server itself")

	restart()
	client.app.version = "1.5.0"
	assert_true((await client.sign_in()).ok)
	assert_eq(client.level_of("barracks"), 1)
	assert_eq(ended, [])


func test_a_player_can_sign_out() -> void:
	await client.sign_in()
	_need_newer_app()
	client.sign_out()
	assert_false(client.is_signed_in())
	assert_false(sessions.has_session("line"))
	assert_true(client.is_update_required())
	assert_eq((await client.sign_in()).reason, TOO_OLD)
	assert_false(sessions.has_session("line"), "nobody new begins here")
	assert_eq((await client.account.delete()).reason, FourXResult.NOT_SIGNED_IN)


func test_a_player_can_delete_their_account() -> void:
	await client.sign_in()
	server.set_min_version(FourXApp.ANDROID, "1.5")
	clock.advance(TOKEN_LIFE)
	line.sent.clear()
	assert_true((await client.account.delete()).ok, "with a new token")
	assert_eq(line.sent.size(), 3)
	assert_false(client.is_signed_in())
	assert_eq(ended, [])

	restart()
	client.app.version = "2"
	await client.sign_in()
	client.account.is_to_be_deleted()
	clock.advance(1)
	assert_true(client.account.is_to_be_deleted())


## It was found out at the start, so the player never got into their base.
func test_a_player_who_is_not_in_can_delete_their_account_too() -> void:
	await client.sign_in()
	server.set_min_version(FourXApp.ANDROID, "1.5")
	restart()
	assert_eq((await client.account.delete()).reason, FourXResult.NOT_SIGNED_IN)
	await client.sign_in()
	assert_false(client.is_signed_in())
	line.lost_answers = 1
	_start(client.account.delete)
	clock.advance(5)
	assert_true(results[0].ok, "also after a lost answer")
	assert_eq(ended, [])
	assert_eq((await client.account.delete()).reason, FourXResult.NOT_SIGNED_IN)


## Nothing is read that could tell, so the player asks again.
func test_asking_again_tells_whether_a_deletion_worked() -> void:
	await client.sign_in()
	_need_newer_app()
	line.lost_answers = 1000
	_start(client.account.delete)
	clock.advance(60)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.lost_answers = 0
	clock.advance(600)
	assert_true(client.is_signed_in())
	_start(client.account.delete)
	clock.advance(5)
	assert_true(results[1].ok)
	assert_false(client.is_signed_in())


func test_nobody_else_can_ask_without_being_in() -> void:
	await client.sign_in()
	restart()
	line.is_cut = true
	_start(client.sign_in)
	clock.advance(60)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.is_cut = false
	assert_eq((await client.account.delete()).reason, FourXResult.NOT_SIGNED_IN)


## The player went on playing on a phone with a newer app. Only signing in could start another
## session here.
func test_nobody_is_left_waiting_when_the_session_is_over() -> void:
	await client.sign_in()
	server.end_session()
	server.set_min_version(FourXApp.ANDROID, "1.5")
	restart()
	await client.sign_in()
	line.sent.clear()
	_start(client.account.delete)
	clock.advance(60)
	assert_eq(results.map(func(result: FourXResult) -> String: return result.reason), _all(1))
	assert_eq(line.sent, [])


## Without a base, no new pack would ever come in.
func test_a_new_pack_that_brings_it_is_not_read() -> void:
	is_following = true
	restart()
	await client.sign_in()
	watch_signals(client)
	line.sent.clear()
	var info := {"id": "4x-client-tests", "version": "2", "minClientVersion": {"android": "1.5"}}
	server.update_pack(ChangedPack.new(PACK_FOLDER, {"pack.json": info}))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(3600)
	assert_eq(told, ["1.5"])
	assert_eq(line.sent.size(), 1)
	assert_signal_not_emitted(client, "pack_changed")
	assert_push_warning_count(0, "and it isn't tried")


## The new pack is on its way when the refusal comes.
func test_gives_up_on_a_pack_without_a_word() -> void:
	is_following = true
	restart()
	await client.sign_in()
	server.answer_delay_seconds = 1
	var units: Array = ChangedPack.new(PACK_FOLDER).content_of("units.json")
	units[0].trainCost.food = 77
	server.update_pack(ChangedPack.new(PACK_FOLDER, {"units.json": units}))
	client.quests.all()
	clock.advance(1.5)
	assert_string_starts_with(line.sent[-1].path, "/content/")
	server.set_min_version(FourXApp.ANDROID, "1.5")
	_start(client.upgrade.bind("farm"))
	clock.advance(600)
	assert_eq(results[0].reason, TOO_OLD)
	assert_eq(told, ["1.5"])
	assert_push_warning_count(0)


func test_the_game_can_do_anything_when_it_hears_it() -> void:
	await client.sign_in()
	client.update_required.connect(func(_min_version: String) -> void: client.sign_out())
	_need_newer_app()
	assert_false(client.is_signed_in())

	server.set_min_version(FourXApp.ANDROID, "")
	client.free()
	client = make_client()
	await client.sign_in()
	client.update_required.connect(func(_min_version: String) -> void: client.queue_free())
	_need_newer_app()
	await get_tree().process_frame
	assert_false(is_instance_valid(client))
	line.sent.clear()
	clock.advance(60)
	assert_eq(line.sent, [])
	client = make_client()


func test_says_that_no_server_can_read_the_version() -> void:
	client.app.version = "v1.4"
	server.set_min_version(FourXApp.ANDROID, "1.5")
	assert_true((await client.sign_in()).ok)
	assert_push_warning('its version "v1.4". Set application/config/version to numbers')


func test_says_that_only_once() -> void:
	client.app.version = ""
	await client.sign_in()
	client.sign_out()
	await client.sign_in()
	assert_push_warning_count(1)


func _need_newer_app() -> void:
	server.set_min_version(FourXApp.ANDROID, "1.5")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)


func _ask_everything() -> void:
	client.quests.all()
	client.store.offers()
	for event: FourXEvent in client.events.all():
		client.events.ranking(event)
		client.events.own_place(event)
		@warning_ignore("missing_await")
		client.events.more_places(event)
	client.map.is_known()
	client.reports.all()
	client.vip.level()
	client.profile.name()
	client.alliance.mine()
	client.account.id()
	client.daily_reward.is_waiting()


func _all(count: int) -> Array[String]:
	var codes: Array[String] = []
	codes.resize(count)
	codes.fill(TOO_OLD)
	return codes


func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
