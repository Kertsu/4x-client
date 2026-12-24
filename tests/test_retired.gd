extends "support/client_test.gd"
## A pack that has taken half of everything out, and has a quest that starts a minute later. What
## the engine says about it is in `scenarios/test_retired.gd`.

const ChangedPack := preload("support/changed_pack.gd")

const QUESTS := "/quests"
const SECONDS_TO_FESTIVAL := 60
## When a quest that is missing is looked for again, after its start.
const SECONDS_TO_LAST_LOOK := 60


func pack_folder() -> String:
	return "res://tests/content_retired"


func before_each() -> void:
	super()
	await client.sign_in()
	line.sent.clear()
	news.clear()


func test_a_row_goes_with_the_last_of_it() -> void:
	server.set_amount("relics", 1)
	server.set_units("knight", 1)
	_wake()
	assert_eq([client.resource_ids(), client.unit_ids()], [["food", "relics"], ["guard", "knight"]])
	news.clear()
	server.set_amount("relics", 0)
	server.set_units("knight", 0)
	_wake()

	assert_eq([client.resource_ids(), client.unit_ids()], [["food"], ["guard"]])
	assert_true("changed" in news)


func test_the_wounded_can_be_healed() -> void:
	server.set_wounded("knight", 2)
	_wake()
	assert_eq(client.unit_ids(), ["guard", "knight"])
	assert_eq(client.missing_for_healing("knight", 2), [])
	assert_true((await client.heal("knight", 2)).ok)
	assert_eq(client.unit_ids(), ["guard", "knight"])
	clock.advance(client.time_left(client.healing()))

	assert_eq([client.units_of("knight"), client.unit_ids()], [2, ["guard", "knight"]])


func test_nothing_is_there_before_signing_in() -> void:
	server.set_units("knight", 1)
	client.sign_out()
	assert_eq(client.unit_ids(), ["guard"])
	assert_eq(reasons(client.missing_for_training("knight", 1)), [FourXResult.NOT_SIGNED_IN])


## The pack still says what it was, for whoever has some of it.
func test_what_a_level_gives_and_costs_stays() -> void:
	assert_eq([client.slots_of("shrine"), client.last_level_of("shrine")], [2, 2])
	assert_eq(client.cost_of_upgrade("shrine").resources, {"food": 10})
	assert_eq(client.find_role("hermit").grants, {"buildQueues": 1})
	assert_eq(client.find_item("charm").effect, FourXItem.PERK)


func test_reads_the_quests_once_when_one_starts() -> void:
	_look()
	assert_eq(line.sent_to(QUESTS).size(), 1)
	_play(SECONDS_TO_FESTIVAL - 1)
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [1, ["after-party"]])
	_play(1)
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [2, ["festival", "after-party"]])
	_play(3600)
	assert_eq(line.sent_to(QUESTS).size(), 2)


func test_reads_nothing_at_the_start_while_nobody_asks() -> void:
	_look()
	clock.advance(SECONDS_TO_FESTIVAL + 10)
	assert_eq(line.sent_to(QUESTS).size(), 1)
	_look()
	assert_eq(_quest_ids(), ["festival", "after-party"])


func test_a_quest_that_starts_during_a_sleep() -> void:
	_look()
	let_phone_sleep(3600)
	_play(10)
	# The token has run out by then, so the second read is sent twice.
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [3, ["festival", "after-party"]])


func test_a_quest_that_starts_without_a_connection() -> void:
	_look()
	line.is_cut = true
	_play(SECONDS_TO_FESTIVAL + 10)
	assert_eq(_quest_ids(), ["after-party"])
	line.is_cut = false
	_play(60)
	assert_eq(_quest_ids(), ["festival", "after-party"])


func test_an_answer_that_was_asked_for_before_the_start() -> void:
	_look()
	clock.advance(SECONDS_TO_FESTIVAL - 1)
	client.quests._keeper.outdate()
	line.seconds_back = 2
	_look()
	clock.advance(2)
	line.seconds_back = 0
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [2, ["after-party"]])
	clock.advance(0)
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [3, ["festival", "after-party"]])


## The app is too old for the server, so only a new one would hear of the quest.
func test_an_app_that_was_refused_asks_for_no_quest() -> void:
	client.app = FourXApp.new(FourXApp.ANDROID, "1.0.0")
	_look()
	server.set_min_version(FourXApp.ANDROID, "2.0.0")
	_wake()
	assert_true(client.is_update_required())
	line.sent.clear()
	_play(SECONDS_TO_FESTIVAL + SECONDS_TO_LAST_LOOK + 10)
	assert_eq(line.sent, [])


## The badge goes by the same quests.
func test_the_badge_makes_it_read_too() -> void:
	server.set_level("hall", 1)
	_look()
	clock.advance(SECONDS_TO_FESTIVAL)
	assert_eq(client.quests.waiting(), 0)
	clock.advance(0)
	assert_eq(line.sent_to(QUESTS).size(), 2)


func test_a_server_that_is_behind_is_asked_again_and_then_no_more() -> void:
	_look()
	server.skip(-2)
	_play(SECONDS_TO_FESTIVAL + 4)
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [2, ["after-party"]])
	_play(2)
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [3, ["festival", "after-party"]])


func test_a_server_without_the_quest_is_not_asked_for_ever() -> void:
	server.update_pack(ChangedPack.new(pack_folder(), {"quests.json": {"quests": []}}))
	_look()
	_play(SECONDS_TO_FESTIVAL + SECONDS_TO_LAST_LOOK + 1)
	assert_eq(line.sent_to(QUESTS).size(), 4)
	_play(3600)
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [4, []])


## Then the client can't know. It hears of the quest with the next read, whatever that is for.
func test_a_pack_that_hides_its_quests() -> void:
	client.free()
	client = FourXClient.new(
		line, ChangedPack.new(pack_folder(), {"quests.json": null}), sessions, clock
	)
	add_child_autofree(client)
	await client.sign_in()
	line.sent.clear()
	_play(SECONDS_TO_FESTIVAL + 10)
	assert_eq([line.sent_to(QUESTS).size(), _quest_ids()], [1, ["after-party"]])
	await client.upgrade("hall")
	_look()
	assert_eq(_quest_ids(), ["festival", "after-party"])


## One can still open it for whoever has it, so the server names both.
func test_a_quest_names_only_what_can_still_be_reached() -> void:
	var asked := [
		{"anyOf": [{"buildingId": "shrine", "level": 1}, {"buildingId": "hall", "level": 2}]}
	]
	var steps := [{"reach": asked, "reward": {}}]
	var quest := {"id": "temple", "reset": "none", "requires": asked, "steps": steps}
	var pack := ChangedPack.new(pack_folder(), {"quests.json": {"quests": [quest]}})
	server.update_pack(pack)
	_look()

	var temple := client.quests.all()[0]
	for missing: FourXMissing in [temple.missing[0], temple.steps[0].missing[0]]:
		assert_eq(missing.any_of.map(_id_of), ["hall"])


## The same for an event and an offer.
func test_an_event_and_an_offer_name_only_what_can_still_be_reached() -> void:
	var asked := [
		{"anyOf": [{"researchId": "lore", "level": 1}, {"buildingId": "hall", "level": 2}]}
	]
	var event := {
		"id": "feast",
		"durationSeconds": 60,
		"requires": asked,
		"rules": [{"on": "building.upgraded", "points": 1}],
		"tiers": [{"points": 1, "reward": {}}],
	}
	var offer := {
		"id": "deal", "currency": "food", "price": 1, "reward": {}, "requires": {"levels": asked}
	}
	server.update_pack(
		ChangedPack.new(pack_folder(), {"events.json": [event], "store.json": [offer]})
	)
	server.add_event("feast")
	client.events.all()
	client.store.offers()
	clock.advance(0)

	assert_eq(client.events.all()[0].missing[0].any_of.map(_id_of), ["hall"])
	assert_eq(client.store.offers()[0].locked_by[0].any_of.map(_id_of), ["hall"])


func _wake() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	clock.advance(0)


func _look() -> void:
	client.quests.all()
	clock.advance(0)


## Asks four times a second, like a screen.
func _play(seconds: float) -> void:
	for step: int in int(seconds * 4):
		clock.advance(0.25)
		_look()


func _quest_ids() -> Array:
	return client.quests.all().map(func(quest: FourXQuest) -> String: return quest.id)


func _id_of(option: FourXLevelRequirement) -> String:
	return option.id
