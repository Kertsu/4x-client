extends "support/client_test.gd"
## The inbox: asking and listening, and being right after everything that files a report.

const SECONDS_PER_DAY := 24 * 3600
## The clock of the tests starts at midnight, and the pack's day at four.
const SECONDS_TO_NEXT_DAY := 4 * 3600

var reports: FourXReports


func before_each() -> void:
	super()
	reports = client.reports
	reports.changed.connect(_note.bind("reports"))
	await client.sign_in()
	server.set_units("guard", 9)
	server.set_amount("gems", 50)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	line.sent.clear()
	news.clear()


func test_knows_nothing_until_the_server_has_answered() -> void:
	assert_false(reports.is_known())
	assert_eq(reports.all(), [])
	assert_null(reports.find("one"))

	clock.advance(0)
	assert_eq(news, ["reports"])
	assert_true(reports.is_known())
	assert_eq(reports.all(), [])
	assert_eq(line.sent.size(), 1)


func test_knows_nothing_without_a_player() -> void:
	await client.store.buy("crate-deal")
	_look()
	assert_eq(reports.all().size(), 1)
	client.sign_out()
	assert_false(reports.is_known())
	assert_eq(reports.all(), [])
	assert_null(reports.find("purchase:crate-deal:1"))


## The screen only goes on asking. Nobody tells it to read.
func test_the_report_of_a_march_is_there_when_it_is_home() -> void:
	_look()
	await client.marches.send_to_spawn("den", {"guard": 4})
	var march := client.marches.all()[0]
	_show_for(5.75)
	assert_null(reports.find(march.id))
	_show_for(0.5)

	var report: FourXMarchReport = reports.find(march.id)
	assert_eq([report.outcome, report.march_id], [FourXMarch.WON, march.id])
	assert_eq(report.happened_ms, march.returns_ms)
	assert_eq(reports.all().size(), 1)


func test_the_report_of_a_march_is_there_after_a_sleep() -> void:
	_look()
	await client.marches.send_to_spawn("den", {"guard": 4})
	let_phone_sleep(600)
	_show_for(6)
	assert_eq(_kinds(), ["march.fought"])


func test_is_read_again_after_a_purchase_and_a_claim() -> void:
	_look()
	await client.store.buy("crate-deal")
	_look()
	assert_eq(_kinds(), [FourXReport.PURCHASE])
	assert_eq(reports.all()[0].reward.items, {"food-crate": 1})

	clock.advance(1)
	await client.daily_reward.claim()
	_look()
	assert_eq(_kinds(), [FourXReport.DAILY_REWARD, FourXReport.PURCHASE])


## Less than a minute after the last read, so only the new day can be the reason.
func test_is_read_again_when_the_server_pays_for_quests() -> void:
	server.set_quest_points("spender", 0, 3)
	clock.advance(SECONDS_TO_NEXT_DAY - 10)
	_look()
	_look()
	line.sent.clear()
	_show_for(9.75)
	assert_eq(line.sent_to("/reports").size(), 0)
	_show_for(0.5)
	assert_eq(_kinds(), [FourXReport.QUEST])
	assert_eq(reports.all()[0].reward.resources, {"planks": 5})


## Another player's attack, for example, gives no sign.
func test_is_read_once_a_minute_while_somebody_asks() -> void:
	_look()
	line.sent.clear()
	_show_for(59)
	assert_eq(line.sent_to("/reports").size(), 0)
	_show_for(1.5)
	assert_eq(line.sent_to("/reports").size(), 1)

	line.sent.clear()
	clock.advance(600)
	assert_eq(line.sent_to("/reports").size(), 0, "nobody asks")


func test_keeps_the_inbox_without_a_connection() -> void:
	await client.store.buy("crate-deal")
	_look()
	line.is_cut = true
	_show_for(120)
	assert_eq(_kinds(), [FourXReport.PURCHASE])
	line.is_cut = false
	_show_for(30)
	assert_eq(_kinds(), [FourXReport.PURCHASE])


func test_what_a_game_does_to_a_report_changes_nothing() -> void:
	await client.store.buy("crate-deal")
	_look()
	var id := reports.all()[0].id
	for report: FourXReport in [reports.all()[0], reports.find(id)]:
		report.kind = "nothing"
		report.reward.items.clear()
		report.payload.clear()
	reports.all().clear()

	assert_eq(_kinds(), [FourXReport.PURCHASE])
	assert_eq(reports.find(id).reward.items, {"food-crate": 1})
	assert_eq([reports.find(id).payload["offerId"]], ["crate-deal"])


## What the server says of the player themselves isn't among the others.
func test_says_who_else_was_in_it() -> void:
	var own_id := sessions.find_session("line").base_id
	var profiles := {
		own_id: {"name": "Me", "avatar": "first", "allianceTag": null},
		"other": {"name": "Ada", "avatar": "second", "allianceTag": "TAG"},
	}
	var report_id := server.add_report("base.attacked", {"profiles": profiles})
	_look()
	for report: FourXReport in [reports.all()[0], reports.find(report_id)]:
		assert_eq([report.kind, report.players.size()], ["base.attacked", 1])
		assert_eq(report.players[0].name, "Ada")


## The base is only settled for an answer about it. The reports that come of that are filed when the
## inbox is opened, with the same content.
func test_reading_the_base_files_nothing() -> void:
	await client.marches.send_to_spawn("den", {"guard": 4})
	clock.advance(6)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(6)
	var food := client.amount_of("food")
	_look()
	_look()
	assert_eq(_kinds(), ["march.fought"])
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	_look()
	assert_eq(_kinds(), ["march.fought"])
	assert_eq(client.amount_of("food"), food, "the reward came once")


## Its limit starts over, or a test sets it, and the purchase is still another one.
func test_every_purchase_has_a_report() -> void:
	await client.store.buy("crate-deal")
	server.set_purchases("crate-deal", 0)
	clock.advance(1)
	await client.store.buy("crate-deal")
	clock.advance(SECONDS_PER_DAY)
	await client.store.buy("crate-deal")
	_look()
	assert_eq(_kinds().count(FourXReport.PURCHASE), 3)


## Asks once, like a screen that comes into view, and lets the answer come in.
func _look() -> void:
	reports.all()
	clock.advance(0)


## A screen that asks four times a second.
func _show_for(seconds: float) -> void:
	for time: int in int(seconds * 4):
		reports.all()
		clock.advance(0.25)


func _kinds() -> Array:
	return reports.all().map(func(report: FourXReport) -> String: return report.kind)
