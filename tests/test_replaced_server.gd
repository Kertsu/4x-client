extends "support/live_pack_test.gd"
## An engine is replaced by one with another pack, and for a while both answer.

const PackFollower := preload("res://addons/4x_client/content/pack_follower.gd")
const Servers := preload("support/servers.gd")

var servers: Servers


func start_server() -> FourXConnection:
	super()
	servers = Servers.new(meddler, server.update_pack)
	return servers


## It slept through one version, so it knows neither of the two packs that it finds.
func test_finds_out_which_of_two_unknown_packs_is_the_new_one() -> void:
	var middle := _pack(70)
	var newest := _pack(80)
	servers.answer_in_turn([newest, middle, middle, middle, middle, middle, middle, middle])
	client.quests.all()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(5)
	servers.outdated = [middle]
	servers.answer_in_turn([middle, newest])
	server.set_amount("gems", 77)
	for step: int in 25:
		client.quests.all()
		if step % 5 == 0:
			client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(1)
	assert_eq(prices[-1], [80.0, 40.0], "soon after the old one has said that it is one")
	assert_lt(prices.size(), 3)
	assert_eq(client.amount_of("gems"), 77)

	# Then it stays.
	var changes := prices.size()
	for step: int in 60:
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(1)
	assert_eq(prices.size(), changes)


## Signing in got the new pack, and the first answers after it are from the old server.
func test_a_player_who_signs_in_meanwhile_stays_with_the_new_pack() -> void:
	restart()
	servers.answer_in_turn([_pack(70)])
	await client.sign_in()
	assert_eq(_prices(), [70.0, 30.0])
	server.set_amount("gems", 77)
	servers.answer_in_turn([old_pack])
	for step: int in 12:
		client.quests.all()
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(1)
	assert_ne(client.amount_of("gems"), 77)

	servers.outdated = [old_pack]
	servers.answer_in_turn([old_pack, _pack(70)])
	for step: int in 60:
		client.quests.all()
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(1)
	assert_eq(prices, [])
	assert_eq(client.amount_of("gems"), 77)


## The pack was from the new server and the base from the old one, so it is read again.
func test_reads_a_base_again_that_is_of_another_server() -> void:
	var newer := _pack(70)
	restart()
	servers.choose = func(request: FourXConnection.Request) -> ChangedPack:
		var is_first_base := (
			line.sent_to(MANIFEST).is_empty() and request.path.begins_with("/bases/")
		)
		return old_pack if is_first_base else newer
	await client.sign_in()
	assert_eq(_prices(), [70.0, 30.0])
	server.set_amount("gems", 77)
	clock.advance(1)
	assert_eq(client.amount_of("gems"), 77)
	assert_eq(prices, [])


## The phone had the new pack already, so only the base tells that an old server is there.
func test_the_first_base_can_give_an_old_server_away() -> void:
	var newer := _pack(70)
	servers.answer_in_turn([newer])
	client.quests.all()
	clock.advance(1)
	assert_eq(prices.size(), 1)
	restart()
	servers.choose = func(request: FourXConnection.Request) -> ChangedPack:
		return old_pack if request.path.begins_with("/bases/") else newer
	await client.sign_in()
	server.set_amount("gems", 77)
	clock.advance(5)
	assert_ne(client.amount_of("gems"), 77)
	assert_eq(_prices(), [70.0, 30.0])

	servers.answer_in_turn([newer])
	clock.advance(2)
	assert_eq(client.amount_of("gems"), 77)
	assert_eq(prices.size(), 1)


## Several servers have the same old pack, and each notices in its own time.
func test_what_one_outdated_server_says_holds_for_the_others() -> void:
	var newest := _pack(80)
	var first := _pack(70)
	var second := _pack(70)
	servers.answer_in_turn([newest])
	client.quests.all()
	clock.advance(1)
	assert_eq(prices, [[80.0, 40.0]])

	server.set_amount("gems", 77)
	servers.outdated = [first]
	servers.answer_in_turn([first, second])
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(5)
	assert_ne(client.amount_of("gems"), 77)
	assert_eq(line.sent_to(MANIFEST).size(), 1)
	servers.answer_in_turn([newest])
	clock.advance(2)
	assert_eq(client.amount_of("gems"), 77)
	assert_eq(prices.size(), 1)


## The developers have gone back, and the server with the pack in use says so itself.
func test_goes_back_soon_when_the_server_says_so() -> void:
	var newer := _pack(70)
	servers.answer_in_turn([newer])
	client.quests.all()
	clock.advance(1)
	servers.outdated = [newer]
	servers.answer_in_turn([newer, old_pack])
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(8)
	assert_eq(prices, [[70.0, 30.0], [50.0, 10.0]])


## A server that is outdated names its pack with that, and this is no news.
func test_a_refusal_of_an_outdated_server_starts_nothing() -> void:
	servers.outdated = [old_pack]
	servers.answer_in_turn([old_pack, _pack(70)])
	for step: int in 100:
		client.quests.all()
		clock.advance(1)
	assert_eq(prices, [[70.0, 30.0]])
	assert_true(client.is_online())
	assert_lt(line.sent_to(MANIFEST).size(), 4)


## It has the pack already, but bases can still come from the old one.
func test_a_server_that_starts_names_nothing() -> void:
	meddler.meddle = func(_request: FourXConnection.Request, _answer: Variant) -> Variant:
		var starting := FourXConnection.Answer.of(503, '{"error": "SERVER_STARTING"}', "1")
		starting.pack_hash = _hash_of(_pack(70))
		return starting
	client.quests.all()
	clock.advance(20)
	assert_eq(line.sent_to(MANIFEST), [])


## The next pack is on its way when the one that is ready gets its base.
func test_a_pack_that_is_ready_does_not_stop_the_next_one() -> void:
	var middle := _pack(70)
	var newest := _pack(80)
	var stage := [0]
	server.answer_delay_seconds = 1
	servers.choose = func(request: FourXConnection.Request) -> ChangedPack:
		var is_content := request.path.begins_with("/content/")
		var is_base := request.path.trim_prefix("/bases/") == client._base().id
		match stage[0]:
			0:
				return old_pack if is_base else middle
			1:
				return middle if is_base else newest
		return newest if is_content or stage[0] == 3 else middle
	client.quests.all()
	clock.advance(9)
	assert_eq(prices, [], "ready, and no base yet")

	stage[0] = 1
	client.store.offers()
	for step: int in 40:
		clock.advance(0.25)
		if _is_for_a_file(line.sent[-1]):
			break
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(2)
	assert_eq(prices, [[70.0, 30.0]])
	stage[0] = 3
	clock.advance(60)
	assert_eq(prices, [[70.0, 30.0], [80.0, 40.0]], "without another question of the game")


## While it waited for a base, an old server named a pack that can't be used.
func test_a_ready_pack_is_used_after_one_that_was_given_up() -> void:
	var unusable := _unusable_pack()
	var newer := _pack(70)
	servers.choose = func(request: FourXConnection.Request) -> ChangedPack:
		return old_pack if request.path.trim_prefix("/bases/") == client._base().id else newer
	client.quests.all()
	clock.advance(5)
	assert_eq(prices, [], "ready, and no base yet")

	servers.choose = func(request: FourXConnection.Request) -> ChangedPack:
		return old_pack if request.path.trim_prefix("/bases/") == client._base().id else unusable
	client.store.offers()
	clock.advance(5)
	assert_push_warning("resources should be a list")
	servers.answer_in_turn([newer])
	client.vip.level()
	client.events.all()
	clock.advance(1)
	assert_eq(prices, [[70.0, 30.0]])


## The same, and the first answer of the new server is the base itself.
func test_a_ready_pack_needs_no_manifest_when_a_base_names_it() -> void:
	var unusable := _unusable_pack()
	var newer := _pack(70)
	servers.choose = func(request: FourXConnection.Request) -> ChangedPack:
		return old_pack if request.path.trim_prefix("/bases/") == client._base().id else newer
	client.quests.all()
	clock.advance(5)
	assert_eq(prices, [], "ready, and no base yet")

	servers.choose = func(request: FourXConnection.Request) -> ChangedPack:
		return old_pack if request.path.trim_prefix("/bases/") == client._base().id else unusable
	client.store.offers()
	clock.advance(5)
	assert_push_warning("resources should be a list")
	servers.answer_in_turn([newer])
	line.sent.clear()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(20)
	assert_eq(prices, [[70.0, 30.0]])
	assert_eq(line.sent_to(MANIFEST), [])
	assert_push_warning_count(1)

	# It still hears of the next one.
	servers.answer_in_turn([_pack(80)])
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(5)
	assert_eq(prices, [[70.0, 30.0], [80.0, 40.0]])


## The one that gave the first base was the new one, and the manifest came from the old one.
func test_a_doubt_from_signing_in_is_over_soon() -> void:
	servers.choose = func(request: FourXConnection.Request) -> ChangedPack:
		return _pack(70) if request.path.begins_with("/bases/") else old_pack
	restart()
	await client.sign_in()
	assert_eq(_prices(), [50.0, 10.0])
	servers.answer_in_turn([_pack(70)])
	clock.advance(10)
	assert_eq(prices, [[70.0, 30.0]])


## Its name comes again and again after that of another pack, which nobody has any more.
func test_a_pack_that_was_given_up_is_not_asked_for_again() -> void:
	var unusable := _unusable_pack()
	servers.answer_in_turn([unusable])
	client.quests.all()
	clock.advance(2)
	assert_push_warning("resources should be a list")

	var is_first := [true]
	servers.choose = func(_request: FourXConnection.Request) -> ChangedPack:
		var chosen := _pack(70) if is_first[0] else unusable
		is_first[0] = false
		return chosen
	line.sent.clear()
	for step: int in 720:
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(10)
	assert_push_warning("it is the one of another server")
	assert_between(line.sent_to(MANIFEST).size(), 1, 5)
	assert_eq(prices, [])


## A read that an old server answers is asked again a second later, like the engine wants it.
func test_does_not_believe_a_server_that_was_replaced() -> void:
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(1)
	server.set_amount("gems", 77)
	server.update_pack(old_pack)
	line.sent.clear()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(5)
	assert_ne(client.amount_of("gems"), 77)
	assert_between(line.sent.size(), 5, 7)

	server.update_pack(_pack(70))
	clock.advance(2)
	assert_eq(client.amount_of("gems"), 77)
	assert_eq(prices.size(), 1)


## No answer since signing in has named the pack from before.
func test_knows_the_pack_from_before_without_being_told() -> void:
	restart()
	line.before_sending = func(request: FourXConnection.Request) -> void:
		if request.path.ends_with("/vip"):
			server.update_pack(_pack(70))
	await client.sign_in()
	clock.advance(1)
	assert_eq(prices, [[70.0, 30.0]])

	line.before_sending = Callable()
	server.set_amount("gems", 77)
	server.update_pack(old_pack)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(5)
	assert_ne(client.amount_of("gems"), 77)


## Two servers answer in turn, as while an engine is being replaced.
func test_does_not_go_back_and_forth_between_two_servers() -> void:
	server.set_amount("wood", 1000)
	var turns := [0]
	line.before_sending = func(_request: FourXConnection.Request) -> void:
		turns[0] += 1
		server.update_pack(_pack(70) if turns[0] % 3 else old_pack)
	for step: int in 300:
		client.quests.all()
		client.store.offers()
		clock.advance(1)
		assert_true(_prices() in [[50.0, 10.0], [70.0, 30.0]])
		if not prices.is_empty():
			assert_eq(_prices(), [70.0, 30.0], "it stays")
	assert_eq(prices, [[70.0, 30.0]])

	# An order that the old server still runs counts all the same.
	line.before_sending = func(_request: FourXConnection.Request) -> void:
		server.update_pack(old_pack)
	var results: Array[FourXResult] = []
	line.sent.clear()
	_order(client.upgrade.bind("hall"), results)
	assert_true(results[0].ok)
	assert_eq(client.builds().size(), 1)
	assert_eq(_prices()[1], 30.0)
	clock.advance(0.5)
	assert_string_ends_with(line.sent[1].path, client._base().id, "its base is of the old server")


## The answer that names the new pack is from one server, and the manifest from the other.
func test_the_manifest_of_the_old_server_is_no_news() -> void:
	line.before_sending = func(request: FourXConnection.Request) -> void:
		var is_old := request.path == MANIFEST and line.sent_to(MANIFEST).size() == 1
		server.update_pack(old_pack if is_old else _pack(70))
	client.quests.all()
	clock.advance(0.5)
	assert_eq(prices, [])
	assert_eq(_files_read(), 0)
	clock.advance(1)
	assert_eq(prices, [[70.0, 30.0]])
	assert_eq(line.sent_to(MANIFEST).size(), 2)


## For the engine that is no way back, but a game's developers can do it.
func test_goes_back_when_nobody_has_the_new_pack_any_more() -> void:
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(1)
	server.update_pack(old_pack)
	client.quests.all()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(PackFollower.RETURN_SECONDS - 5)
	assert_eq(prices, [[70.0, 30.0]])
	clock.advance(30)
	assert_eq(prices, [[70.0, 30.0], [50.0, 10.0]])
	assert_true(client.is_online())

	server.update_pack(_pack(70))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(PackFollower.RETURN_SECONDS + 30)
	assert_eq(prices.size(), 3)


## It gave out its pack, and no other request ever gets to it.
func test_gives_up_when_the_new_server_is_gone() -> void:
	var newer := _pack(70)
	line.before_sending = func(request: FourXConnection.Request) -> void:
		var is_seen := request.path.begins_with("/content/") or line.sent.size() == 1
		server.update_pack(newer if is_seen else old_pack)
	client.quests.all()
	clock.advance(1)
	assert_eq(_files_read(), 2)
	clock.advance(1800)
	assert_eq(prices, [])
	assert_eq(_prices(), [50.0, 10.0])
	assert_lt(line.sent.size(), 40)

	# It is back, and nobody asks for the base.
	line.before_sending = Callable()
	server.update_pack(newer)
	client.store.offers()
	clock.advance(1)
	assert_eq(prices, [[70.0, 30.0]])
