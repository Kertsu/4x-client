extends "scenario_test.gd"
## Another name and another tag for an alliance of three: who may do it, what it costs, how long it
## takes until the next one, and who hears of it. The pack is their own, because the others ask for
## nothing.

const SECONDS_UNTIL_SEEN := 30
const SECONDS_BETWEEN_CHANGES := 60

var ada: OtherPlayer
var bob: OtherPlayer


func pack_folder() -> String:
	return "res://tests/content_with_identity"


func test_a_new_name_and_tag_are_paid_once() -> void:
	await _start()
	assert_eq(_purse(client), [100, 4])
	assert_true((await client.alliance.change_identity("  New Hall ", "NEW")).ok)
	assert_eq(_identity(client), ["New Hall", "NEW"])
	assert_eq(_purse(client), [70, 3])

	await pass_time(SECONDS_BETWEEN_CHANGES)
	assert_true((await client.alliance.change_identity("Old Hall")).ok)
	assert_eq(_identity(client), ["Old Hall", "NEW"])
	await pass_time(SECONDS_BETWEEN_CHANGES)
	assert_true((await client.alliance.change_identity("", "OLD")).ok)
	assert_eq(_identity(client), ["Old Hall", "OLD"])
	assert_eq(_purse(client), [10, 1])


func test_what_stays_the_same_is_free_and_needs_no_wait() -> void:
	await _start()
	for new_name: String in ["The Hall", " The Hall\n", ""]:
		for tag: String in ["HALL", ""]:
			assert_eq(client.alliance.missing_for_identity(new_name, tag), [])
			assert_true((await client.alliance.change_identity(new_name, tag)).ok)
	assert_eq(_purse(client), [100, 4])

	# None of these has started a wait.
	assert_true((await client.alliance.change_identity("The Hall", "NEW")).ok)
	assert_eq(client.alliance.missing_for_identity("The Hall", "NEW"), [])
	assert_true((await client.alliance.change_identity("The Hall", "NEW")).ok)
	assert_eq(_purse(client), [70, 3])


func test_other_capital_letters_are_a_change() -> void:
	await _start()
	assert_true((await client.alliance.change_identity("the hall")).ok)
	assert_eq(_identity(client), ["the hall", "HALL"])
	await _expect_refusal_of(client, "", "Hall", "IDENTITY_COOLDOWN")
	await pass_time(SECONDS_BETWEEN_CHANGES)
	assert_true((await client.alliance.change_identity("", "Hall")).ok)
	assert_eq(_identity(client), ["the hall", "Hall"])
	assert_eq(_purse(client), [40, 2])


func test_the_whole_alliance_waits_to_the_millisecond() -> void:
	await _start()
	await _let_in(ada, "elder")
	assert_true((await client.alliance.change_identity("", "NEW")).ok)
	assert_eq(client.alliance.missing_for_identity("", "TWO")[0].needed, SECONDS_BETWEEN_CHANGES)
	await _look_later(ada.client)
	# Ada's client can't know of the wait. The server does.
	assert_eq(ada.client.alliance.missing_for_identity("", "TWO"), [])
	var result := await ada.client.alliance.change_identity("", "TWO")
	assert_eq(result.reason, "IDENTITY_COOLDOWN")

	await pass_time(SECONDS_BETWEEN_CHANGES - SECONDS_UNTIL_SEEN - 0.001)
	await _expect_refusal_of(client, "", "TWO", "IDENTITY_COOLDOWN")
	await pass_time(0.001)
	assert_eq(client.alliance.missing_for_identity("", "TWO"), [])
	assert_true((await ada.client.alliance.change_identity("", "TWO")).ok)
	assert_eq([_purse(ada.client), _purse(client)], [[70, 3], [70, 3]])


func test_refuses_in_the_engines_order() -> void:
	await _start()
	var long := "a".repeat(65)
	await _expect_refusal_of(ada.client, "New", "NEW", "NOT_IN_ALLIANCE")
	# It doesn't even look for an alliance then.
	assert_eq((await ada.client.alliance.change_identity(long)).reason, "BAD_REQUEST")
	await _let_in(ada, "novice")
	await _expect_refusal_of(ada.client, long, "!", "BAD_REQUEST")
	await _expect_refusal_of(ada.client, " ", "!", "NOT_PERMITTED")
	assert_eq((await ada.client.alliance.change_identity("Admins", "bad")).reason, "NOT_PERMITTED")
	await _expect_refusal_of(ada.client, "", "", "NOT_PERMITTED")

	# The second round is during the wait, which comes after what is wrong with the texts.
	for round_number: int in 2:
		await _expect_refusal_of(client, long, "!", "BAD_REQUEST")
		await _expect_refusal_of(client, "New", long, "BAD_REQUEST")
		await _expect_refusal_of(client, " ", "!", "INVALID_NAME")
		await _expect_refusal_of(client, " ", "bad", "INVALID_NAME")
		await _expect_only_the_server(client, "Admins", "!", "NAME_NOT_ALLOWED")
		for tag: String in ["A", "ABCDE", "N W", "NEW "]:
			await _expect_refusal_of(client, "New", tag, "INVALID_TAG")
		await _expect_only_the_server(client, "New", "bad", "TAG_NOT_ALLOWED")
		if round_number == 0:
			assert_true((await client.alliance.change_identity("New Hall")).ok)


func test_a_name_or_tag_of_another_alliance_is_taken() -> void:
	await _start()
	assert_true((await ada.client.alliance.found("Élan", "ÄB1")).ok)
	await _expect_only_the_server(client, " éLAN ", "NEW", "NAME_TAKEN")
	await _expect_only_the_server(client, "New", "äb1", "TAG_TAKEN")
	await _expect_only_the_server(client, "élan", "äb1", "NAME_TAKEN")

	# The old ones are free at once.
	assert_true((await client.alliance.change_identity("New", "NEW")).ok)
	assert_true((await ada.client.alliance.change_identity("THE HALL", "hall")).ok)
	# The wait comes before that somebody has it.
	await _expect_refusal_of(client, "the hall", "HALL", "IDENTITY_COOLDOWN")


func test_needs_the_price() -> void:
	await _start(false)
	assert_eq(_purse(client), [100, 0])
	await _expect_refusal_of(client, "New", "NEW", "INSUFFICIENT_ITEMS")
	assert_true((await ada.client.alliance.found("Other", "OTH")).ok)
	assert_eq((await client.alliance.change_identity("other", "NEW")).reason, "NAME_TAKEN")

	assert_true((await client.daily_reward.claim()).ok)
	for tag: String in ["ONE", "TWO", "TRE"]:
		assert_true((await client.alliance.change_identity("", tag)).ok)
		await pass_time(SECONDS_BETWEEN_CHANGES)
	assert_eq(_purse(client), [10, 1])
	await _expect_refusal_of(client, "New", "", "INSUFFICIENT_RESOURCES")
	assert_true((await client.use_item("seal")).ok)
	assert_eq(
		reasons(client.alliance.missing_for_identity("New", "NEW")),
		["INSUFFICIENT_RESOURCES", "INSUFFICIENT_ITEMS"]
	)
	await _expect_refusal_of(client, "New", "NEW", "INSUFFICIENT_RESOURCES")
	# What is free is still free.
	assert_true((await client.alliance.change_identity("The Hall", "TRE")).ok)


func test_no_lost_answer_pays_twice() -> void:
	await _start()
	line.lost_answers = 1
	start(client.alliance.change_identity.bind("New Hall", "NEW"))
	await pass_time(5)
	assert_true(results[-1].ok)
	assert_eq(_purse(client), [70, 3])

	# With another key, it is what the alliance has already.
	assert_true((await client.alliance.change_identity("New Hall", "NEW")).ok)
	assert_eq(_purse(client), [70, 3])


func test_every_member_hears_of_another_tag() -> void:
	await _start()
	await _let_in(ada, "elder")
	await _let_in(bob, "novice")
	await _look_later(ada.client)
	assert_true((await ada.client.alliance.change_identity("", "NEW")).ok)
	await _look_later(client)
	await _look_later(bob.client)
	for player: FourXClient in [client, ada.client, bob.client]:
		assert_eq(_identity(player), ["The Hall", "NEW"])
		var report := await _newest_report(player)
		assert_eq(report.kind, "alliance.tagChanged")
		assert_eq(str(report.payload.byBaseId), _id_of(ada))
		assert_eq([report.payload.oldTag, report.payload.newTag], ["HALL", "NEW"])
		assert_false(report.is_read)

	# Nobody hears of another name.
	await pass_time(SECONDS_BETWEEN_CHANGES)
	assert_true((await client.alliance.change_identity("New Hall")).ok)
	assert_eq(str((await _newest_report(client)).payload.byBaseId), _id_of(ada))


## Whoever changes it.
func test_the_next_tag_takes_the_place_of_the_report() -> void:
	await _start()
	await _let_in(ada, "elder")
	assert_true((await client.alliance.change_identity("", "NEW")).ok)
	var first := await _newest_report(client)
	assert_true((await client.reports.mark_read(first.id)).ok)
	await pass_time(SECONDS_BETWEEN_CHANGES)
	assert_true((await ada.client.alliance.change_identity("", "TWO")).ok)

	var second := await _newest_report(client)
	assert_eq([second.payload.oldTag, second.payload.newTag], ["NEW", "TWO"])
	assert_false(second.is_read)
	assert_ne(second.id, first.id)
	assert_null(client.reports.find(first.id))


func test_a_quest_counts_another_tag() -> void:
	await _start()
	await _let_in(ada, "elder")
	client.quests.all()
	await pass_time(0)
	assert_eq(client.quests.all()[0].steps[0].progress, 0)
	assert_true((await client.alliance.change_identity("New Hall", "NEW")).ok)
	assert_eq(await _progress(client), 1)
	assert_eq(await _progress(ada.client), 0, "only for the one who did it")
	await pass_time(SECONDS_BETWEEN_CHANGES)
	assert_true((await client.alliance.change_identity("The Hall")).ok)
	assert_eq(await _progress(client), 1, "a name counts for nothing")


## Nobody has asked the client since Bob gave the alliance another name, so it still shows the old
## one, and the player leaves that in its field.
func test_takes_back_nothing_that_another_member_changed() -> void:
	await _start()
	await _let_in(bob, "elder")
	assert_true((await bob.client.alliance.change_identity("New Hall")).ok)
	await pass_time(SECONDS_BETWEEN_CHANGES)
	assert_true((await client.alliance.change_identity("The Hall", "TWO")).ok)
	assert_eq(_identity(client), ["New Hall", "TWO"])


## Three players on the server. The first one leads an alliance, and everybody can pay.
func _start(is_rich: bool = true) -> void:
	await client.sign_in()
	ada = join()
	await ada.client.sign_in()
	bob = join()
	await bob.client.sign_in()
	if is_rich:
		for player: FourXClient in [client, ada.client, bob.client]:
			assert_true((await player.daily_reward.claim()).ok)
	assert_true((await client.alliance.found("The Hall", "HALL")).ok)
	await pass_time(1)


func _let_in(player: OtherPlayer, rank_id: String) -> void:
	await let_into_alliance(player, client)
	assert_true((await client.alliance.set_rank(_id_of(player), rank_id)).ok)
	await pass_time(1)
	player.client.notification(NOTIFICATION_APPLICATION_RESUMED)
	player.client.alliance.is_known()
	await pass_time(0)


## Long enough for the client to look for what others did.
func _look_later(player: FourXClient) -> void:
	await pass_time(SECONDS_UNTIL_SEEN)
	player.alliance.is_known()
	await pass_time(0)


## The server refuses for the first thing that the client said was missing.
func _expect_refusal_of(player: FourXClient, new_name: String, tag: String, reason: String) -> void:
	var missing := player.alliance.missing_for_identity(new_name, tag)
	var result := await player.alliance.change_identity(new_name, tag)
	assert_eq([result.reason, reasons(missing).slice(0, 1)], [reason, [reason]])


## The server refuses for what the client can't know.
func _expect_only_the_server(
	player: FourXClient, new_name: String, tag: String, reason: String
) -> void:
	assert_does_not_have(reasons(player.alliance.missing_for_identity(new_name, tag)), reason)
	assert_eq((await player.alliance.change_identity(new_name, tag)).reason, reason)


func _newest_report(player: FourXClient) -> FourXReport:
	player.notification(NOTIFICATION_APPLICATION_RESUMED)
	player.reports.all()
	await pass_time(0)
	return player.reports.all()[0]


func _progress(player: FourXClient) -> int:
	player.quests.all()
	await pass_time(0)
	return player.quests.all()[0].steps[0].progress


func _identity(player: FourXClient) -> Array[String]:
	var mine := player.alliance.mine()
	return [mine.name, mine.tag]


func _purse(player: FourXClient) -> Array[int]:
	return [player.amount_of("food"), player.items_of("seal")]


func _id_of(player: OtherPlayer) -> String:
	return player.sessions.find_session("line").base_id
