extends "scenario_test.gd"
## The inbox: what the server writes down, when, and who gets to read it.
##
## The scenarios start on a Thursday at midnight. A day starts at 4, and a week on Saturday.

const SECONDS_TO_NEXT_DAY := 4 * SECONDS_PER_HOUR


func test_a_new_base_has_no_reports() -> void:
	await client.sign_in()
	assert_eq(await _kinds(), [])
	assert_true(client.reports.is_known())


func test_a_win_is_reported_when_the_march_is_home() -> void:
	await _start_with_guards(client, 4)
	assert_eq(await _kinds(), [])
	await client.marches.send_to_spawn("den", {"guard": 4})
	var march := client.marches.all()[0]
	await pass_time(3)
	assert_eq(finished().slice(-1), ["den won"])
	assert_eq(await _kinds(), [], "not when it fights")
	await pass_time(2.9)
	assert_eq(await _kinds(), [])

	await pass_time(0.1)
	assert_eq(await _kinds(), ["march.fought"])
	var report: FourXMarchReport = client.reports.find(march.id)
	assert_eq([report.march_id, report.happened_ms], [march.id, march.returns_ms])
	assert_eq([report.spawn_id, report.encounter_id, report.level], ["den", "wolves", 1])
	assert_eq(report.outcome, FourXMarch.WON)
	assert_eq([report.losses, report.enemy_losses], [{"guard": 1}, {"guard": 1}])
	assert_eq(report.reward.resources, {"food": 30, "planks": 2})
	assert_eq(report.reward.items, {"permit": 1})
	assert_eq(report.players, [])


func test_a_loss_and_a_draw_bring_nothing() -> void:
	await _start_with_guards(client, 2)
	await client.marches.send_to_spawn("cave", {"guard": 1})
	await pass_time(1)
	await client.marches.send_to_spawn("den", {"guard": 1})
	await pass_time(6)
	assert_eq(await _outcomes(), ["den draw", "cave lost"])
	for report: FourXReport in client.reports.all():
		assert_eq([report.reward.resources, report.reward.items], [{}, {}])


func test_nobody_there_and_called_back_are_reported_too() -> void:
	await _start_with_guards(client, 5)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(1)
	await client.marches.send_to_spawn("den", {"guard": 1})
	await pass_time(5)
	await client.marches.send_to_spawn("cave", {"guard": 1})
	await pass_time(1)
	await client.marches.recall(client.marches.all()[-1])
	await pass_time(1)
	assert_eq(await _outcomes(), ["cave recalled", "den no-target", "den won"])
	assert_eq(await _kinds(), ["march.recalled", "march.no-target", "march.fought"])


func test_a_march_called_back_before_the_first_step_is_reported_at_once() -> void:
	await _start_with_guards(client, 1)
	await client.marches.send_to_spawn("den", {"guard": 1})
	await client.marches.recall(client.marches.all()[0])
	assert_eq(await _outcomes(), ["den recalled"])


## The store for food is full.
func test_the_reward_is_what_there_was_room_for() -> void:
	await _start_with_guards(client, 3)
	await pass_time(1000)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await pass_time(6)
	await _look()
	var report := client.reports.all()[0]
	assert_eq(report.reward.resources, {"food": 0, "planks": 2})
	assert_eq(report.reward.items, {"permit": 1})


## An order settles and saves the base before anybody opens the inbox.
func test_each_march_is_reported_once_whoever_looks_first() -> void:
	await _start_with_guards(client, 4)
	await client.marches.send_to_spawn("den", {"guard": 2})
	await pass_time(6)
	await client.upgrade("storehouse")
	await _look()
	client.quests.is_known()
	await pass_time(0)
	assert_eq(await _outcomes(), ["den won"])

	await client.marches.send_to_spawn("den", {"guard": 2})
	clock.sleep(600)
	skip(600)
	await _read_again()
	assert_eq(await _outcomes(), ["den no-target", "den won"])
	var ids := client.reports.all().map(func(report: FourXReport) -> String: return report.id)
	restart()
	await client.sign_in()
	await _look()
	assert_eq(client.reports.all().map(func(report: FourXReport) -> String: return report.id), ids)


## The engine adds amounts up from the last time it saved the base, and opening the inbox saves it
## only when there is a new report. Both show in the last digit: it would be 235 if the inbox saved
## every time, and also if it never did.
func test_only_a_new_report_saves_the_base() -> void:
	await _start_with_guards(client, 1)
	await client.upgrade("woodcutter")
	await pass_time(62)
	await client.marches.send_to_spawn("den", {"guard": 1})
	for seconds: int in [8, 1]:
		await pass_time(seconds)
		await _read_again()
		await _look()
	await pass_time(4)
	await _read_again()
	assert_eq(client.amount_of("wood"), 234)


func test_purchases_say_what_they_really_gave() -> void:
	await client.sign_in()
	await client.store.buy("crate-deal")
	await pass_time(1)
	await client.store.buy("first-steps")
	assert_eq(await _kinds(), [FourXReport.PURCHASE, FourXReport.PURCHASE])

	var steps := client.reports.all()[0]
	assert_eq([steps.payload["offerId"]], ["first-steps"])
	assert_eq(steps.reward.items, {"permit": 2})
	assert_eq(steps.reward.resources["gems"], 1)
	assert_between(steps.reward.resources["food"], 890, 900, "of the 5000 that were promised")
	var crate := client.reports.all()[1]
	assert_eq([crate.reward.resources, crate.reward.items], [{}, {"food-crate": 1}])


## The daily reward and four purchases, all at one moment.
func test_reports_of_one_moment_have_the_order_of_their_ids() -> void:
	await client.sign_in()
	await client.daily_reward.claim()
	await client.store.buy("first-steps")
	await client.store.buy("crate-deal")
	await client.store.buy("permit-trade")
	await client.store.buy("permit-trade")
	await pass_time(1)
	await client.upgrade("storehouse")
	await pass_time(10)
	await _look()
	assert_eq(
		client.reports.all().map(func(report: FourXReport) -> String: return report.id.left(23)),
		[
			"sign-in:2026-01-01T00:0",
			"purchase:permit-trade:2",
			"purchase:permit-trade:1",
			"purchase:first-steps:1",
			"purchase:crate-deal:1",
		]
	)


func test_the_daily_reward_is_reported() -> void:
	await client.sign_in()
	await client.daily_reward.claim()
	assert_eq(await _kinds(), [FourXReport.DAILY_REWARD])
	var report := client.reports.all()[0]
	assert_eq(report.payload, {"streak": 1.0})
	assert_eq([report.reward.resources, report.reward.items], [{}, {}])


## A limit that starts over doesn't start the ids over, or the second purchase had no report.
func test_a_purchase_on_the_next_day_is_another_one() -> void:
	await client.sign_in()
	await client.store.buy("crate-deal")
	await sleep_days(1)
	await client.store.buy("crate-deal")
	assert_eq(await _kinds(), [FourXReport.PURCHASE, FourXReport.PURCHASE])


func test_a_claimed_quest_has_no_report() -> void:
	await client.sign_in()
	await client.upgrade("storehouse")
	await pass_time(10)
	assert_true((await client.quests.claim("settle-in", 0)).ok)
	assert_eq(await _kinds(), [])


## Both steps of the quest are paid with one report.
func test_the_server_reports_what_it_pays_for_quests() -> void:
	await client.sign_in()
	await client.store.buy("first-steps")
	await client.store.buy("crate-deal")
	await client.store.buy("permit-trade")
	await pass_time(SECONDS_TO_NEXT_DAY - 0.1)
	assert_false(FourXReport.QUEST in await _kinds())

	await pass_time(0.1)
	assert_eq((await _kinds()).slice(0, 1), [FourXReport.QUEST])
	var report := client.reports.all()[0]
	assert_eq([report.payload["questId"]], ["spender"])
	assert_eq([report.payload["steps"]], [[0.0, 1.0]])
	assert_eq(report.reward.resources, {"planks": 6})
	assert_eq(report.happened_ms % (SECONDS_PER_DAY * 1000), SECONDS_TO_NEXT_DAY * 1000)
	await sleep_days(1)
	assert_eq((await _kinds()).count(FourXReport.QUEST), 1)


## Nobody looks for two weeks. The march came home at the start of them, and the week that counted
## ended soon after.
func test_reports_are_dated_when_it_happened_and_not_when_somebody_looked() -> void:
	await _start_with_guards(client, 3)
	await client.upgrade("storehouse")
	await pass_time(10)
	await client.upgrade("sawmill")
	await pass_time(30)
	await client.marches.send_to_spawn("den", {"guard": 3})
	await sleep_days(14)
	assert_eq(await _kinds(), [FourXReport.QUEST, "march.fought"])
	var reports := client.reports.all()
	assert_eq([reports[0].payload["questId"]], ["works"])
	assert_eq([reports[0].payload["periodStart"]], ["2025-12-27T04:00:00.000Z"])
	assert_lt(reports[1].happened_ms, reports[0].happened_ms)


func test_only_the_newest_fifty_are_there() -> void:
	await _start_with_guards(client, 1)
	for time: int in 52:
		await client.marches.send_to_spawn("den", {"guard": 1})
		await pass_time(0.5)
		await client.marches.recall(client.marches.all()[-1])
		await pass_time(0.5)
	await _look()
	var reports := client.reports.all()
	assert_eq(reports.size(), 50)
	assert_eq(reports[0].happened_ms - reports[-1].happened_ms, 49 * 1000)


func test_every_player_has_an_inbox_of_their_own() -> void:
	var other := join()
	await client.sign_in()
	await other.client.sign_in()
	await client.store.buy("crate-deal")
	assert_eq((await _kinds()).size(), 1)
	assert_eq(await _kinds(other.client), [])
	await other.client.store.buy("crate-deal")
	assert_eq((await _kinds(other.client)).size(), 1)


func _read_again() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look(player: FourXClient = client) -> void:
	player.reports.is_known()
	await pass_time(0)


func _kinds(player: FourXClient = client) -> Array:
	await _look(player)
	return player.reports.all().map(func(report: FourXReport) -> String: return report.kind)


func _outcomes() -> Array:
	await _look()
	return client.reports.all().map(
		func(report: FourXMarchReport) -> String: return "%s %s" % [report.spawn_id, report.outcome]
	)
