extends "support/live_pack_test.gd"
## The server gets another pack while the player is in. GUT also fails a test in which an error is
## logged.

const PackKeeper := preload("res://addons/4x_client/content/pack_keeper.gd")


func test_hears_once_of_a_new_pack() -> void:
	server.update_pack(_pack(70))
	clock.advance(5)
	assert_eq(line.sent, [], "nothing is asked only to find out")
	assert_eq(_prices(), [50.0, 10.0])

	# Any answer will do.
	client.quests.all()
	clock.advance(1)
	assert_eq(prices, [[70.0, 30.0]])
	assert_eq(news, ["pack 70", "changed"])
	assert_eq(_files_read(), 2, "only what is new")

	client.quests.all()
	clock.advance(300)
	assert_eq(prices.size(), 1)
	assert_eq(line.sent_to(MANIFEST).size(), 1)


## Every question goes by the new pack when the signal comes, and what it can't answer yet is empty.
func test_nothing_is_left_of_the_old_pack() -> void:
	server.add_event("busy-hands")
	until_known()
	assert_does_not_have(_known_of_everything(), 0, "it has read them all")
	var newer := _pack(70)
	newer.raise_all_numbers()
	server.update_pack(newer)
	var known_then: Array[int] = []
	client.pack_changed.connect(func() -> void: known_then.append_array(_known_of_everything()))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)

	assert_eq(known_then, [0, 0, 0, 0, 0, 0, 0, 0, 0], "as before the first answer")
	until_known()
	assert_eq(client.store.offers()[0].cost.resources, _first_offer_of(newer))
	assert_eq(client.vip.what_level_gives(1), client._pack.vip.levels[1].gives)
	assert_eq(client.map._grid.size, Vector2i(6, 6))


## The base in hand and its price have to be from the same server.
func test_the_pack_changes_together_with_the_base() -> void:
	server.answer_delay_seconds = 1
	var newer := _pack(70)
	server.update_pack(newer)
	server.set_amount("gems", 77)
	var gems_then: Array[float] = []
	var read_last: Array[String] = []
	client.pack_changed.connect(
		func() -> void:
			gems_then.append(client.amount_of("gems"))
			read_last.append(line.sent[-1].path)
	)
	client.quests.all()
	for step: int in 200:
		clock.advance(0.1)
		var is_new := _prices() == [70.0, 30.0]
		assert_true(is_new or _prices() == [50.0, 10.0], "never a mix")
		assert_eq(is_new, prices.size() == 1, "and never without the signal")
	assert_eq(prices.size(), 1)
	assert_eq(gems_then, [77.0])
	assert_eq(read_last, ["/bases/%s" % client._base().id])


func test_an_order_brings_the_new_pack_too() -> void:
	server.set_amount("wood", 1000)
	server.update_pack(_pack(70))
	var results: Array[FourXResult] = []
	client.pack_changed.connect(func() -> void: news.append("%d builds" % client.builds().size()))
	_order(client.upgrade.bind("hall"), results)
	clock.advance(1)
	_order(client.upgrade.bind("farm"), results)

	assert_true(results[0].ok)
	assert_eq(prices, [[70.0, 30.0]])
	clock.advance(60)
	assert_eq(
		finished().filter(func(entry: String) -> bool: return entry.begins_with("hall")), ["hall 2"]
	)


## A job that ended meanwhile is told once, after the signal, when the game knows its new names.
func test_tells_what_ended_after_the_change() -> void:
	server.add_build("barracks", 5)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	news.clear()
	server.update_pack(_pack(70))
	line.is_cut = true
	let_phone_sleep(3600)
	line.is_cut = false
	clock.advance(30)

	assert_eq(news.count("barracks 1"), 1)
	assert_lt(news.find("pack 70"), news.rfind("changed"))
	assert_eq(prices.size(), 1)
	assert_eq(client.level_of("barracks"), 1)


func test_hears_of_it_after_a_sleep() -> void:
	server.update_pack(_pack(70))
	let_phone_sleep(3600)
	clock.advance(10)
	assert_eq(prices, [[70.0, 30.0]])


func test_hears_of_it_when_the_connection_is_back() -> void:
	line.is_cut = true
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(120)
	assert_eq(prices, [])
	line.is_cut = false
	clock.advance(30)
	assert_eq(prices, [[70.0, 30.0]])


## Without a connection nobody can say that the pack is broken, so it isn't put off for that.
func test_has_it_soon_after_a_long_time_without_a_connection() -> void:
	server.update_pack(_pack(70))
	line.before_sending = func(request: FourXConnection.Request) -> void:
		if _is_for_a_file(request):
			line.is_cut = true
	server.answer_delay_seconds = 0.1
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		return FourXConnection.Answer.none() if _is_for_a_file(request) else answer
	client.quests.all()
	clock.advance(2400)
	assert_true(line.is_cut)
	assert_eq(prices, [])
	line.before_sending = Callable()
	meddler.meddle = Callable()
	line.is_cut = false
	clock.advance(35)
	assert_eq(prices, [[70.0, 30.0]])


## The download breaks off, and what was read is there for the next try.
func test_goes_on_after_a_download_that_broke_off() -> void:
	var newer := _pack(70)
	newer.raise_all_numbers()
	server.update_pack(newer)
	var left := [5]
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if _is_for_a_file(request):
			left[0] -= 1
			line.is_cut = left[0] == 0
		return answer
	client.quests.all()
	clock.advance(120)
	assert_eq(prices, [])

	meddler.meddle = Callable()
	line.is_cut = false
	line.sent.clear()
	clock.advance(60)
	assert_eq(prices.size(), 1, "also while nobody asks for anything")
	assert_lt(_files_read(), 19 - 4 + 1)


## The next one came up while this one was read, so it isn't one from before.
func test_two_new_packs_in_a_row() -> void:
	var later := _pack(80)
	var name_of_later := _hash_of(later)
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if _is_for_a_file(request):
			answer.pack_hash = name_of_later
		return answer
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(1)
	assert_eq(prices, [[70.0, 30.0]])

	meddler.meddle = Callable()
	server.update_pack(later)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(2)
	assert_eq(prices, [[70.0, 30.0], [80.0, 40.0]])


## An operator changed the secret of the tokens with the pack, so every token is refused once.
func test_gets_a_new_token_on_the_way() -> void:
	var costs := {"/quests": 70, MANIFEST: 80, "/bases/": 90}
	for path: String in costs:
		var cost: int = costs[path]
		var old_token := [""]
		meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
			if path in request.path and not old_token[0]:
				old_token[0] = request.token
			if request.token and request.token == old_token[0]:
				return FourXConnection.Answer.of(401, '{"error": "UNAUTHORIZED"}')
			return answer
		server.update_pack(_pack(cost))
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		client.quests.all()
		clock.advance(5)
		assert_eq(old_token.count(""), 0, path)
		assert_eq(prices[-1], [float(cost), cost - 40.0], path)
	assert_eq(prices.size(), costs.size())
	assert_eq(ended, [])


## The manifest names a pack that the game can't use, and every answer names it again.
func test_a_pack_it_can_not_use_is_tried_once() -> void:
	server.update_pack(_unusable_pack())
	for step: int in 100:
		client.quests.all()
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(60)
	assert_push_warning("resources should be a list")
	assert_eq(prices, [])
	assert_eq(_prices(), [50.0, 10.0])
	assert_eq(line.sent_to(MANIFEST).size(), 1)

	# The next one is another matter.
	server.update_pack(_pack(80))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_eq(prices, [[80.0, 40.0]])


func test_a_file_that_stays_wrong_is_tried_less_and_less() -> void:
	server.update_pack(_pack(70))
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if _is_for_a_file(request):
			answer.bytes = "[]".to_utf8_buffer()
		return answer
	for step: int in 3600:
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(1)
	assert_push_warning("WRONG_PACK_FILE")
	assert_eq(prices, [])
	assert_between(_files_read(), 5 * PackKeeper.MOST_TRIES, 12 * PackKeeper.MOST_TRIES)

	# The server went back to the old pack, so there is nothing to try any more.
	server.update_pack(old_pack)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	line.sent.clear()
	clock.advance(1800)
	assert_eq(line.sent_to(MANIFEST), [])

	server.update_pack(_pack(70))
	meddler.meddle = Callable()
	for step: int in 11:
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(60)
	assert_eq(prices, [[70.0, 30.0]])


## There was no room for the pack, and it is the same pack all the same.
func test_a_pack_that_is_not_stored_is_read_once() -> void:
	DirAccess.make_dir_recursive_absolute(KEPT + "/line/manifest.json.new")
	server.update_pack(_pack(70))
	for step: int in 10:
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(10)
	assert_push_error("4x-client can't store the server's pack")
	assert_eq(prices, [[70.0, 30.0]])
	assert_eq(line.sent_to(MANIFEST).size(), 1)


func test_has_it_at_once_after_a_restart() -> void:
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(1)
	restart()
	assert_eq(_prices(), [70.0, 30.0], "before signing in")
	await client.sign_in()
	assert_eq(_prices(), [70.0, 30.0])
	assert_eq(prices.size(), 1, "signing in is no change while the game runs")


## Signing in found the server busy with its pack, and the first answers after it name that.
func test_what_signing_in_did_not_get_comes_later() -> void:
	server.update_pack(_pack(70))
	line.failing_path = MANIFEST
	restart()
	var results: Array[FourXResult] = []
	_order(client.sign_in, results)
	clock.advance(20)
	assert_true(results[0].ok)
	assert_eq(_prices(), [50.0, 10.0])

	line.failing_path = ""
	for step: int in 10:
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(30)
	assert_eq(prices, [[70.0, 30.0]])


func test_a_player_who_leaves_during_the_download_hears_nothing() -> void:
	server.answer_delay_seconds = 1
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(2.5)
	assert_string_starts_with(line.sent[-1].path, "/content/")
	client.sign_out()
	line.sent.clear()
	clock.advance(300)
	assert_eq(line.sent, [])
	assert_eq(prices, [])
	assert_push_warning_count(0, "and nothing went wrong")


## They have a pack that works, and signing in gave no newer one. There is only the server with that
## one, so it is believed from the first answer on.
func test_a_returning_player_waits_for_no_pack() -> void:
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(1)
	var unusable := _unusable_pack()
	for slow_path: String in [MANIFEST, "/content/files/", ""]:
		restart()
		server.update_pack(_pack(80) if slow_path else unusable)
		line.before_sending = func(request: FourXConnection.Request) -> void:
			var is_slow: bool = slow_path and slow_path in request.path
			server.answer_delay_seconds = 12.0 if is_slow else 0.0
		var results: Array[FourXResult] = []
		_order(client.sign_in, results)
		clock.advance(12)
		assert_true(results[0].ok)
		assert_eq(_prices(), [70.0, 30.0])
		client.quests.all()
		clock.advance(1)
		assert_true(client.quests.is_known(), slow_path)
	assert_push_warning("4x-client can't use the server's pack")


## A single file is too big for the line. Everything else comes, so there is a connection.
func test_a_file_that_never_comes_is_tried_less_and_less() -> void:
	server.update_pack(_pack(70))
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		if not _is_for_a_file(request):
			return answer
		var giving_up := clock.alarm_in(10)
		await giving_up.rang
		return FourXConnection.Answer.none()
	for step: int in 360:
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(10)
	assert_push_warning("NO_ANSWER")
	assert_eq(prices, [])
	assert_between(_files_read(), 5, 40)


## A server that is there and fails is no missing connection.
func test_a_manifest_that_fails_is_tried_less_and_less() -> void:
	server.update_pack(_pack(70))
	line.failing_path = MANIFEST
	for step: int in 360:
		client.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(10)
	assert_push_warning("HTTP_500")
	assert_between(line.sent_to(MANIFEST).size(), 5, 60)


## The real clock can be a frame early, and in a quiet game nothing else begins again.
func test_tries_again_when_its_alarm_rings_early() -> void:
	clock.early_ms = 10
	server.update_pack(_pack(70))
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		return FourXConnection.Answer.none() if _is_for_a_file(request) else answer
	client.quests.all()
	clock.advance(60)
	assert_push_warning("NO_ANSWER")
	meddler.meddle = Callable()
	clock.advance(120)
	assert_eq(prices, [[70.0, 30.0]])


## The time that it wants to wait goes on while the phone sleeps.
func test_tries_again_after_a_sleep() -> void:
	server.update_pack(_pack(70))
	meddler.meddle = func(request: FourXConnection.Request, answer: Variant) -> Variant:
		return FourXConnection.Answer.none() if _is_for_a_file(request) else answer
	client.quests.all()
	clock.advance(1200)
	assert_push_warning("NO_ANSWER")
	meddler.meddle = Callable()
	let_phone_sleep(3600)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(5)
	assert_eq(prices, [[70.0, 30.0]])


## The account goes on with another pack in hand, and the name from the first time is an old one.
func test_signs_in_again_without_reading_the_pack_again() -> void:
	server.end_session()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_false(client.is_signed_in())
	line.failing_path = MANIFEST
	var results: Array[FourXResult] = []
	_order(client.sign_in, results)
	clock.advance(25)
	assert_true(results[0].ok)
	line.failing_path = ""
	line.sent.clear()
	clock.advance(300)
	assert_lt(line.sent_to(MANIFEST).size(), 2)
	assert_eq(prices, [])


## An answer that names no pack is of no server that was replaced.
func test_answers_that_name_no_pack_count() -> void:
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(1)
	meddler.meddle = func(_request: FourXConnection.Request, answer: Variant) -> Variant:
		answer.pack_hash = ""
		return answer
	server.set_amount("gems", 77)
	line.sent.clear()
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(60)
	assert_eq(client.amount_of("gems"), 77)
	assert_lt(line.sent.size(), 4)
	assert_eq(prices.size(), 1)


func test_a_freed_client_reads_no_more() -> void:
	server.answer_delay_seconds = 1
	server.update_pack(_pack(70))
	client.quests.all()
	clock.advance(3.5)
	client.free()
	line.sent.clear()
	clock.advance(300)
	assert_eq(line.sent, [])
	assert_eq(prices, [])
	client = make_client()


func test_the_game_can_do_anything_when_it_hears_of_it() -> void:
	var results: Array[FourXResult] = []
	server.set_amount("wood", 1000)
	client.pack_changed.connect(func() -> void: _order(client.upgrade.bind("farm"), results))
	server.update_pack(_pack(70))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_true(results[0].ok)
	assert_eq(client.builds().size(), 1)

	client.pack_changed.connect(client.sign_out)
	news.clear()
	server.update_pack(_pack(80))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(60)
	assert_eq(news, ["changed", "pack 80"], "nothing comes after that")
	assert_false(client.is_signed_in())


func test_the_game_can_free_the_client_when_it_hears_of_it() -> void:
	client.pack_changed.connect(client.queue_free)
	server.update_pack(_pack(70))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	await get_tree().process_frame
	assert_false(is_instance_valid(client))
	line.sent.clear()
	clock.advance(300)
	assert_eq(line.sent, [])
	client = make_client()


func test_a_folder_never_hears_of_it() -> void:
	var other := FourXClient.new(line, FourXPackFolder.new(PACK_FOLDER), sessions, clock)
	add_child_autofree(other)
	other.pack_changed.connect(_note_change)
	client.sign_out()
	await other.sign_in()
	line.sent.clear()
	server.update_pack(_pack(70))
	for step: int in 10:
		other.quests.all()
		other.notification(NOTIFICATION_APPLICATION_RESUMED)
		clock.advance(60)
	server.update_pack(old_pack)
	server.set_amount("food", 77)
	other.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(0)
	assert_eq(other.amount_of("food"), 77)
	assert_eq(prices, [])
	assert_eq(line.sent_to(MANIFEST), [])


## The ladder appears, and the level that the player has isn't told as a new one.
func test_vip_comes_with_a_pack() -> void:
	var none := ChangedPack.new(PACK_FOLDER, {"vip.json": null})
	server.set_vip_level(2)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.vip.level()
	clock.advance(1)
	assert_eq(finished(), ["vip 2"])
	server.update_pack(none)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_eq(client.vip.last_level(), 0)
	news.clear()
	server.update_pack(_pack(70))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_eq(client.vip.level(), 2)
	assert_eq(finished(), ["pack 70"])


## The map is cut into smaller pieces, and none of the old ones is asked for any more.
func test_the_map_is_cut_anew() -> void:
	var whole_map := Rect2i(0, 0, 5, 5)
	client.map.is_known(whole_map)
	clock.advance(2)
	assert_true(client.map.is_known(whole_map))
	var map: Dictionary = old_pack.content_of("map.json")
	map.maxViewportArea = 4
	server.update_pack(ChangedPack.new(PACK_FOLDER, {"map.json": map}))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(1)
	assert_eq(prices.size(), 1)

	line.sent.clear()
	for step: int in 20:
		client.map.is_known(whole_map)
		clock.advance(0.2)
	assert_true(client.map.is_known(whole_map))
	assert_eq(client.map.spawns_in(whole_map).size(), 3)
	assert_eq(line.sent_to("width=3&height=3"), [])
	assert_eq(line.sent_to("width=2&height=2").size(), 4)


## What the inbox knows doesn't come from the pack, so nothing is told twice or missed.
func test_reports_and_names_stay() -> void:
	server.add_report("base.attacked")
	client.reports.all()
	client.profile.name()
	clock.advance(1)
	var arrived: Array[String] = []
	client.reports.arrived.connect(func(report: FourXReport) -> void: arrived.append(report.kind))
	var name_before := client.profile.name()
	server.update_pack(_pack(70))
	server.add_report("vip.level")
	client.pack_changed.connect(
		func() -> void:
			assert_eq([client.profile.name(), client.reports.all().size()], [name_before, 1])
	)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.reports.all()
	clock.advance(10)
	client.reports.all()
	clock.advance(1)
	assert_eq(prices.size(), 1)
	assert_eq(arrived, ["vip.level"])


## Why the old chances didn't come says nothing about those of the new pack.
func test_a_failure_of_the_chances_is_over_with_the_pack() -> void:
	line.silent_path = "/drops/%s" % client.find_item("lucky-box").drop
	for step: int in 40:
		client.drops.chances_of("lucky-box")
		clock.advance(1)
	assert_eq(client.drops.refusal_of("lucky-box"), "NO_ANSWER")
	var refusals: Array[String] = []
	client.pack_changed.connect(
		func() -> void: refusals.append(client.drops.refusal_of("lucky-box"))
	)
	server.update_pack(_pack(70))
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(60)
	assert_eq(refusals, [""])


func until_known() -> void:
	for step: int in 5:
		_known_of_everything()
		clock.advance(1)


## How much each part knows of what the pack has a say in.
func _known_of_everything() -> Array[int]:
	var whole_map := Rect2i(0, 0, 5, 5)
	return [
		client.store.offers().size(),
		client.quests.all().size(),
		client.events.all().size(),
		client.daily_reward.next_reward().resources.size(),
		client.map.spawns_in(whole_map).size(),
		client.map.nodes_in(whole_map).size(),
		client.drops.chances_of("lucky-box").size(),
		client.vip.points_for(client.vip.level() + 1) if client.vip.is_known() else 0,
		int(client.alliance.are_rewards_known()),
	]


func _first_offer_of(pack: ChangedPack) -> Dictionary:
	var offer: Dictionary = pack.content_of("store.json")[0]
	var price: int = offer.price
	return {offer.currency: price}
