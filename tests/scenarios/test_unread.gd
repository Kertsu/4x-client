extends "scenario_test.gd"
## What is new in the inbox: the server tells it, and the player marks it as read.


func test_a_new_report_is_unread_until_it_is_marked() -> void:
	await client.sign_in()
	await client.store.buy("crate-deal")
	await pass_time(1)
	await client.daily_reward.claim()
	assert_eq(await _new_kinds(), [FourXReport.DAILY_REWARD, FourXReport.PURCHASE])

	assert_true((await client.reports.mark_read("purchase:crate-deal:1")).ok)
	assert_eq(await _new_kinds(), [FourXReport.DAILY_REWARD])
	assert_true((await client.reports.mark_all_read()).ok)
	assert_eq(await _new_kinds(), [])
	restart()
	await client.sign_in()
	await _look()
	assert_eq([client.reports.all().size(), client.reports.unread_count()], [2, 0])


func test_an_id_that_the_server_does_not_have_changes_nothing() -> void:
	await client.sign_in()
	await client.store.buy("crate-deal")
	await _look()
	assert_true((await client.reports.mark_read("purchase:crate-deal:2")).ok)
	assert_eq((await client.reports.mark_read("")).reason, "BAD_REQUEST")
	assert_eq(client.reports.unread_count(), 1)

	await client.store.buy("crate-deal")
	await _look()
	assert_eq(client.reports.unread_count(), 2, "marked before it was there")


## Nobody has opened the inbox since the march came home, so this files its report.
func test_a_march_that_has_just_come_home_can_be_marked() -> void:
	await _start_with_guards(client, 4)
	await client.marches.send_to_spawn("den", {"guard": 4})
	var march := client.marches.all()[0]
	await pass_time(6)
	assert_true((await client.reports.mark_read(march.id)).ok)
	assert_eq(client.reports.unread_count(), 0)
	assert_true(client.reports.find(march.id).is_read)


## It came home after the last look, so the player has never seen its report.
func test_marking_all_leaves_out_what_the_player_has_not_seen() -> void:
	await _start_with_guards(client, 4)
	await client.store.buy("crate-deal")
	await _look()
	var told: Array[String] = []
	client.reports.arrived.connect(func(report: FourXReport) -> void: told.append(report.kind))
	await client.marches.send_to_spawn("den", {"guard": 4})
	await pass_time(6)
	assert_eq(told, [])
	assert_true((await client.reports.mark_all_read()).ok)
	assert_eq(told, ["march.fought"])
	assert_eq(await _new_kinds(), ["march.fought"])


func test_a_lost_answer_marks_all_the_same() -> void:
	await client.sign_in()
	await client.store.buy("crate-deal")
	await _look()
	line.lost_answers = 1
	start(client.reports.mark_all_read)
	assert_eq(client.reports.unread_count(), 0)
	await pass_time(5)
	assert_true(results[0].ok)
	assert_eq(await _new_kinds(), [])


## The engine adds amounts up from the last time it saved the base. Marking saves it only when there
## is a new report, like opening the inbox. It would be 235 if it saved every time, and if it never
## did.
func test_marking_saves_the_base_only_for_a_new_report() -> void:
	await _start_with_guards(client, 1)
	await client.upgrade("woodcutter")
	await pass_time(62)
	await client.marches.send_to_spawn("den", {"guard": 1})
	for seconds: int in [8, 1]:
		await pass_time(seconds)
		await client.reports.mark_read("nobody's")
	await pass_time(4)
	await client.reports.mark_read("nobody's")
	assert_eq(client.amount_of("wood"), 234)


func test_nobody_marks_the_reports_of_another_player() -> void:
	var other := join()
	await client.sign_in()
	await client.store.buy("crate-deal")
	await other.client.sign_in()
	await other.client.store.buy("crate-deal")
	await _look(other.client)
	assert_true((await other.client.reports.mark_all_read()).ok)
	assert_eq(await _new_kinds(), [FourXReport.PURCHASE])


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look(player: FourXClient = client) -> void:
	player.reports.is_known()
	await pass_time(0)


func _new_kinds() -> Array:
	await _look()
	return (
		client
		. reports
		. all()
		. filter(func(report: FourXReport) -> bool: return not report.is_read)
		. map(func(report: FourXReport) -> String: return report.kind)
	)
