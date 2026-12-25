extends GutTest
## The sample still works with the add-on as it is now. It plays in real time, like a person would.

const BaseScreen := preload("res://samples/base_screen/base_screen.tscn")

const AccountRow := preload("res://samples/base_screen/account_row.gd")
const BonusWording := preload("res://samples/base_screen/bonus_wording.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const VipRow := preload("res://samples/base_screen/vip_row.gd")
const Wording := preload("res://samples/base_screen/wording.gd")

const LONGEST_WAIT_SECONDS := 5.0

var screen: Node


func before_each() -> void:
	screen = BaseScreen.instantiate()
	add_child_autofree(screen)


func test_starts_on_the_fake_server_and_upgrades_a_building() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_eq(_text_of("%Jobs"), "nothing")

	_press("Upgrade")
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("hall to level 2"))


func test_starts_research_and_tells_when_it_is_done() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_true(_is_on_screen("%Research", "Costs 60 wood, 0:15"))

	_press("Research")
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("planning to level 1"))
	assert_true(_is_on_screen("%Research", "Missing: a free queue, already under way"))

	_press("Sleep 1 hour")
	await _until(func() -> bool: return _text_of("%News").contains("planning reached level 1"))


## The second farm can be built, and the third is locked until the hall is better.
func test_shows_every_farm_and_builds_another() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_true(_is_on_screen("%Buildings", "farm, level 1"))
	assert_true(_is_on_screen("%Buildings", "farm 2, level 0"))
	assert_string_contains(_texts_in_row("farm 3, level 0"), "Missing: hall level 2")
	assert_string_contains(_texts_in_row("farm 2, level 0"), "Costs 40 wood, 0:10")
	assert_string_contains(_texts_in_row("farm 2, level 0"), "Nothing missing")

	_press_in("%Buildings", 2)
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("farm 2 to level 1"))
	_press("Sleep 1 hour")
	await _until(func() -> bool: return _text_of("%News").contains("farm 2 is now level 1"))
	assert_true(_is_on_screen("%Buildings", "farm 2, level 1"))


func test_shows_what_the_next_level_brings() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	var farm := "Next level: 3600 → 7200 food made per hour"
	assert_string_contains(_texts_in_row("farm, level 1"), farm)
	assert_string_contains(
		_texts_in_row("farm 2, level 0"), "Next level: 0 → 3600 food made per hour"
	)
	assert_string_contains(
		_texts_in_row("barracks, level 0"), "Next level: 0 → 10 units in one training"
	)
	assert_true(_is_on_screen("%Research", "Next level: 0 → 10 % atk"))
	await _until(func() -> bool: return _texts_in("%Vip").contains("0 → 100 food every day"))
	assert_string_contains(_texts_in("%Vip"), "0 → 1 × speed-up every day")
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")

	_press_in("%Buildings", 1)
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("farm to level 2"))
	_press("Sleep 1 hour")
	await _until(func() -> bool: return _is_on_screen("%Buildings", "farm, level 2"))
	assert_false(_texts_in_row("farm, level 2").contains("Next level"), "it was the last one")


## The game's own pack has no farm, and a guard costs more there.
func test_starts_with_an_old_pack_and_shows_the_prices_of_the_server() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	var old_pack: CheckBox = screen.get_node("%OldPack")
	old_pack.button_pressed = true
	assert_string_contains(_text_of("%News"), "Before signing in: a guard costs 45 food, 0:08.")
	assert_false(_text_of("%News").contains("After signing in"))

	# One request after the other, each as slow as on a phone.
	await wait_until(
		func() -> bool: return _text_of("%News").contains("After signing in"),
		2 * LONGEST_WAIT_SECONDS
	)
	assert_string_contains(_text_of("%News"), "After signing in: a guard costs 20 food, 0:03.")
	assert_true(_is_on_screen("%Units", "Costs 20 food, 0:03"))
	assert_true(_is_on_screen("%Buildings", "farm, level 1"))
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")


func test_hears_of_a_price_that_was_raised() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_true(_is_on_screen("%Units", "Costs 20 food, 0:03"))
	for cost: int in [25, 30]:
		_press("Raise a price")
		var told := "The server has a new pack: a guard costs %d food, 0:03." % cost
		await _until(func() -> bool: return _text_of("%News").contains(told))
		assert_true(_is_on_screen("%Units", "Costs %d food, 0:03" % cost))
		assert_eq(_text_of("%News").count(told), 1)
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")

	# The rows are other ones now, and work.
	_press_in("%Buildings", 1)
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("farm to level 2"))


func test_says_that_the_app_is_too_old() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	_press("Need a newer app")
	await _until(func() -> bool: return _text_of("%Status").begins_with("This version is too old"))
	assert_true(_text_of("%News").contains("from version 2.0.0 on"))
	assert_false(_is_shown("%Base"))
	assert_false(_is_shown("%TryAgain"))
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")

	# The clock goes on behind it, and nothing brings the base back.
	await get_tree().create_timer(0.6).timeout
	assert_true(_text_of("%Status").begins_with("This version is too old"))
	assert_false(_is_shown("%Base"))

	# That holds until the app is started again, which is another server here.
	_press("New player")
	await get_tree().create_timer(0.5).timeout
	assert_true(_text_of("%Status").begins_with("This version is too old"))
	assert_false(_is_shown("%TryAgain"))


func test_an_account_can_be_deleted_with_an_old_app() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	_press("Need a newer app")
	await _until(func() -> bool: return _text_of("%Status").begins_with("This version is too old"))
	_press("Delete the account")
	_press("Yes, delete everything")
	await _until(func() -> bool: return _text_of("%Status").begins_with("Your account will be"))
	assert_true(_is_shown("%TryAgain"))


## Such an app knows nothing about the account when it was refused at the start.
func test_offers_to_delete_only_what_an_old_app_can() -> void:
	var folder := FourXPackFolder.new("res://samples/base_screen/pack")
	var server := FourXFakeServer.new(folder)
	var client := FourXClient.new(server, folder)
	add_child_autofree(client)
	client.app = FourXApp.new(FourXApp.ANDROID, "1.0.0")
	var row := AccountRow.new(client)
	add_child_autofree(row)
	assert_true((await client.sign_in()).ok)
	row.redraw()
	assert_false(row._button.visible, "it isn't known yet")

	assert_true((await client.account.delete()).ok)
	assert_true((await client.sign_in()).ok)
	client.account.is_known()
	await client.account.changed
	server.set_min_version(FourXApp.ANDROID, "2.0.0")
	await client.update_required
	# Else the test would end inside the signal, and free a client that is still telling.
	await get_tree().process_frame
	row.redraw()
	assert_false(row._button.visible, "only a new app can take it back")

	var other := FourXClient.new(server, folder)
	add_child_autofree(other)
	other.app = FourXApp.new(FourXApp.ANDROID, "1.0.0")
	await other.sign_in()
	var other_row := AccountRow.new(other)
	add_child_autofree(other_row)
	other_row.redraw()
	assert_true(other_row._button.visible)


## Whoever has a hospital keeps it, and what was reached can still be claimed.
func test_shows_a_new_season() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	_press_in("%Buildings", 1)
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("farm to level 2"))
	_press("Sleep 1 hour")
	_press("3 wounded")
	_press("New season")
	await _until_the_pack_is_new()
	assert_string_contains(_texts_in_row("hospital, level 2"), "nobody gets this any more")
	await _until(func() -> bool: return _texts_in("%Quests").contains("daily-work"))
	assert_false(_texts_in("%Quests").contains("harvest-festival"), "it starts later")

	_press_shown("%Quests", "Claim")
	await _until(func() -> bool: return not _texts_in("%Quests").contains("daily-work"))
	_press("Sleep 1 hour")
	await _until(func() -> bool: return _texts_in("%Quests").contains("harvest-festival"))
	var quests := _texts_in("%Quests")
	assert_lt(quests.find("harvest-festival"), quests.find("settle-in"), "in the pack's order")
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")


## The rows follow what the base has.
func test_a_row_comes_with_the_first_of_what_was_taken_out() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	_press("New season")
	await _until_the_pack_is_new()
	assert_true(_is_on_screen("%Buildings", "hall, level 1"))
	assert_false(_texts_in("%Buildings").contains("hospital"))
	_press("3 wounded")
	await _until(func() -> bool: return _texts_in("%Buildings").contains("hospital, level 2"))
	_press("Raise a price")
	await _until(func() -> bool: return _is_on_screen("%Units", "Costs 25 food, 0:03"))
	assert_string_contains(_texts_in_row("hospital, level 2"), "nobody gets this any more")


func test_says_nothing_about_the_next_vip_level_until_the_level_is_known() -> void:
	var folder := FourXPackFolder.new("res://samples/base_screen/pack")
	var client := FourXClient.new(FourXFakeServer.new(folder), folder)
	add_child_autofree(client)
	var row := VipRow.new(client)
	add_child_autofree(row)
	row.redraw()

	for label: Label in row.find_children("*", "Label", true, false):
		assert_false(label.visible and label.text.contains("Next level"))


func test_says_only_what_the_next_level_changes() -> void:
	var now := {
		"grants": {"marches": 1, "buildQueues": 1},
		"modifiers": [{"stat": "atk", "percent": 5}, {"stat": "atk", "percent": 2.5}],
		"trainCapacity": 10,
		"storage": {"food": 500},
	}
	var next := {
		"grants": {"marches": 1, "scouts": 2},
		"modifiers":
		[
			{"stat": "atk", "percent": 7.5},
			{"stat": "hp", "percent": 5, "class": "horse", "when": "defending"},
		],
		"effects": [{"type": "gatherSpeed", "percent": 20, "resource": "food"}],
		"storage": {"food": 500},
	}
	var changes := BonusWording.next_level(_building_bonus(now), _building_bonus(next))
	assert_eq(
		changes,
		(
			"Next level: 10 → no limit units in one training, 0 → 2 scouts, "
			+ "0 → 5 % hp of horse when defending, 0 → 20 % gatherSpeed of food, "
			+ "1 → 0 builds at once"
		)
	)
	assert_eq(BonusWording.next_level(_building_bonus(now), null), "")
	assert_eq(
		BonusWording.next_level(_building_bonus(now), _building_bonus(now)), "Next level: the same"
	)


func test_says_how_many_buildings_are_missing() -> void:
	var missing := FourXMissing.new("PREREQUISITE_NOT_MET")
	missing.any_of = [
		FourXLevelRequirement.new(FourXLevelRequirement.BUILDING, "farm", 3, 2),
		FourXLevelRequirement.new(FourXLevelRequirement.RESEARCH, "planning", 1, 1),
	]

	assert_eq(Wording.missing([missing]), "Missing: 2 × farm level 3 or planning level 1")


func test_tells_why_an_order_is_refused() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")

	_press("Train")
	await _until(func() -> bool: return _text_of("%News").contains("TRAINING_BUILDING_NOT_BUILT"))


func test_opens_a_crate_and_speeds_a_job_up() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_string_contains(_texts_in("%Items"), "food-crate, 0 here")

	_press("5 of every item")
	await _until(func() -> bool: return _texts_in("%Items").contains("food-crate, 5 here"))
	_press_in("%Items", 0)
	await _until(func() -> bool: return _texts_in("%Items").contains("food-crate, 4 here"))

	_press("Upgrade")
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("hall to level 2: 0:15"))
	await _until(func() -> bool: return _texts_in("%Items").contains("hall to level 2"))
	_press_in("%Items", 1)
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("hall to level 2: 0:0"))
	assert_string_contains(_texts_in("%Items"), "speed-up, 4 here")


func test_opens_an_egg_and_shows_what_was_in_it() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_string_contains(_texts_in("%Items"), "Gives one of these by chance")
	await _until(func() -> bool: return _texts_in("%Items").contains("For sure within"))
	assert_string_contains(_texts_in("%Items"), "20.0 % hurry: 2 × speed-up")
	assert_string_contains(_texts_in("%Items"), "For sure within 20 more: helping-hand")

	_press("5 of every item")
	await _until(func() -> bool: return _texts_in("%Items").contains("lucky-egg, 5 here"))
	_press("Rare egg next")
	_press_in("%Items", 5)
	await _until(func() -> bool: return _text_of("%News").contains("It was 1 × helping-hand."))
	assert_string_contains(_text_of("%News"), "You got 5 gems, 1 × second-builder.")
	assert_string_contains(_texts_in("%Items"), "lucky-egg, 4 here")
	assert_string_contains(_texts_in("%Items"), "second-builder, 6 here")
	assert_string_contains(_texts_in("%Items"), "For sure within 20 more")
	# Decided too, because an egg can have another egg in it.
	_press("Rare egg next")
	_press_in("%Items", 5)
	await _until(func() -> bool: return _texts_in("%Items").contains("lucky-egg, 3 here"))
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")


func test_says_what_paid_a_debt() -> void:
	var opening := FourXOpening.new()
	opening.entries = {"dust": 2, "nothing": 1}
	opening.debt_paid = {"food": 80}

	assert_eq(
		Wording.opening(opening),
		"It was 2 × dust, 1 × nothing. You got nothing, and 80 food paid your debt."
	)


func test_chooses_a_role_for_good() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_true(_is_on_screen("%Role", "Gives +1 builds at once"))
	assert_true(_is_on_screen("%Role", "Gives +1 researches at once"))

	_press_in("%Role", 0)
	await _until(func() -> bool: return _is_on_screen("%Role", "mason, yours"))
	assert_true(_is_on_screen("%Role", "scholar"))
	_press_in("%Role", 1)
	await _until(func() -> bool: return _text_of("%News").contains("ROLE_ALREADY_CHOSEN"))


func test_uses_a_perk_and_says_what_the_next_one_would_end() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	_press("5 of every item")
	await _until(func() -> bool: return _texts_in("%Items").contains("second-builder, 5 here"))
	assert_true(_is_on_screen("%Items", "Gives +1 builds at once for 2:00"))

	_press_in("%Items", 2)
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("second-builder works for"))
	var foreman := "Gives +2 builds at once, +1 researches at once for 0:45, and ends second-builder"
	assert_string_contains(_texts_in("%Items"), foreman)
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")

	_press_in("%Items", 3)
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("foreman works for"))
	_press("Sleep 1 hour")
	await _until(func() -> bool: return _text_of("%News").contains("foreman doesn't work any more"))
	assert_false(_text_of("%News").contains("second-builder"))
	assert_eq(_text_of("%Jobs"), "nothing")


func test_gives_the_daily_reward_and_the_next_one_a_day_later() -> void:
	await _until(func() -> bool: return _texts_in("%DailyReward").contains("Waiting: 50 food"))
	assert_true(_texts_in("%DailyReward").contains("Days in a row: 0"))

	_press("Claim")
	await _until(func() -> bool: return _text_of("%News").contains("You got 50 food, 1 × foreman"))
	assert_true(_texts_in("%DailyReward").contains("Days in a row: 1"))
	assert_true(_texts_in("%DailyReward").contains("Next: 100 wood, 1 × food-crate, 20 VIP points"))

	_press("Sleep 1 day")
	await _until(
		func() -> bool:
			return _texts_in("%DailyReward").contains("Waiting: 100 wood, 1 × food-crate")
	)
	_press("Claim")
	await _until(func() -> bool: return _text_of("%News").contains("food-crate, 20 VIP points."))


func test_shows_the_vip_level_and_the_way_to_the_next() -> void:
	await _until(
		func() -> bool: return _is_on_screen("%Vip", "Level 0: 0 of 50 points for the next one")
	)
	assert_true(_is_on_screen("%Vip", "Nothing every day"))
	await _until(func() -> bool: return _texts_in("%Store").contains("Missing: VIP level 1"))
	_press("5 of every item")
	await _until(func() -> bool: return _texts_in("%Items").contains("vip-points-50, 5 here"))
	assert_true(_is_on_screen("%Items", "Gives 50 VIP points"))

	_press_in("%Items", 4)
	await _until(func() -> bool: return _text_of("%News").contains("You reached VIP level 1."))
	assert_true(_is_on_screen("%Vip", "Level 1: 50 of 150 points for the next one"))
	assert_false(_texts_in("%Store").contains("VIP level"))
	var bar: ProgressBar = screen.get_node("%Vip").find_children("*", "ProgressBar", true, false)[0]
	assert_eq([bar.min_value, bar.value, bar.max_value], [50.0, 50.0, 150.0])


func test_claims_what_the_vip_level_gives_every_day() -> void:
	await _until(func() -> bool: return _is_on_screen("%Vip", "Nothing every day"))
	_press("Claim for VIP")
	await _until(func() -> bool: return _text_of("%News").contains("NO_VIP_DAILY_REWARD"))
	_press("5 of every item")
	await _until(func() -> bool: return _texts_in("%Items").contains("vip-points-50, 5 here"))
	_press_in("%Items", 4)
	await _until(func() -> bool: return _is_on_screen("%Vip", "Waiting: 100 food, 1 × speed-up"))

	_press("Claim for VIP")
	await _until(func() -> bool: return _text_of("%News").contains("the reward of your VIP level"))
	assert_true(_is_on_screen("%Vip", "Tomorrow: 100 food, 1 × speed-up"))
	var reported := "Got 100 food, 1 × speed-up for VIP level 1"
	await _until(func() -> bool: return _texts_in("%Reports").contains(reported))
	_press("Sleep 1 day")
	await _until(func() -> bool: return _is_on_screen("%Vip", "Waiting: 100 food, 1 × speed-up"))

	for time: int in 2:
		_press("5 of every item")
		await _until(func() -> bool: return _texts_in("%Items").contains("vip-points-50, 5 here"))
		for left: int in [4, 3, 2, 1]:
			_press_in("%Items", 4)
			var title := "vip-points-50, %d here" % left
			await _until(func() -> bool: return _texts_in("%Items").contains(title))
	await _until(func() -> bool: return _texts_in("%Vip").contains("Waiting: 200 food, 2 gems"))
	_press("Claim for VIP")
	await _until(func() -> bool: return _texts_in("%Vip").contains("Tomorrow: 200 food, 2 gems"))
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")


func test_starts_over_as_a_new_player() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	_press("5 of every item")
	await _until(func() -> bool: return _texts_in("%Items").contains("food-crate, 5 here"))

	_press("New player")
	await _until(func() -> bool: return _texts_in("%Items").contains("food-crate, 0 here"))
	_press("5 of every item")
	await _until(func() -> bool: return _texts_in("%Items").contains("food-crate, 5 here"))


func test_shows_quests_and_claims_what_is_waiting() -> void:
	await _until(func() -> bool: return _texts_in("%Quests").contains("Rewards waiting: 0"))
	assert_string_contains(_texts_in("%Quests"), "first-guards, locked, first claim everything of")
	assert_true(_is_on_screen("%Quests", "0 of 1 for 50 planks. Missing: hall level 2"))

	_press("Upgrade")
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("hall to level 2"))
	_press("Sleep 1 hour")
	await _until(func() -> bool: return _is_on_screen("%Quests", "1 of 1 for 50 planks"))

	_press_shown("%Quests", "Claim")
	await _until(func() -> bool: return _text_of("%News").contains("You got 50 planks."))
	assert_true(_is_on_screen("%Quests", "1 of 1 for 50 planks, claimed"))


func test_sells_crates_until_the_limit_and_again_the_next_day() -> void:
	await _until(func() -> bool: return _texts_in("%Store").contains("crate-deal, 3 of 3 left"))
	assert_true(_is_on_screen("%Store", "Costs 2 gems. Gives 1 × food-crate"))
	assert_true(_is_on_screen("%Store", "Missing: hall level 2"))

	for left: int in [2, 1, 0]:
		await _until(func() -> bool: return _can_press("%Store", "Buy"))
		_press_shown("%Store", "Buy")
		var title := "crate-deal, %d of 3 left" % left
		await _until(func() -> bool: return _texts_in("%Store").contains(title))
	await _until(func() -> bool: return _texts_in("%Items").contains("food-crate, 3 here"))
	assert_true(_is_on_screen("%Store", "Missing: sold out"))

	_press("Sleep 1 day")
	await _until(func() -> bool: return _texts_in("%Store").contains("crate-deal, 3 of 3 left"))


func test_shows_an_offer_that_begins_soon_and_what_there_is_no_room_for() -> void:
	await _until(func() -> bool: return _texts_in("%Store").contains("harvest-deal"))
	_press("Offer for 10 s")
	await _until(func() -> bool: return _texts_in("%Store").contains("harvest-deal, begins in"))
	assert_string_contains(_texts_in("%Store"), "Missing: it isn't on sale")

	_press("Fill the stores")
	await _until(func() -> bool: return _texts_in("%Store").contains("40 planks, no room for 40"))
	_press("Sleep 1 hour")
	await _until(func() -> bool: return _texts_in("%Store").contains("harvest-deal, over"))


func test_shows_an_event_that_begins_and_scores_in_it() -> void:
	await _until(func() -> bool: return _text_of("%Events") == "none")
	_press("Event for 30 s")
	await _until(
		func() -> bool: return _text_of("%Events").begins_with("building-spree, begins in")
	)
	assert_string_contains(_text_of("%Events"), "    5 points for 20 planks\n")
	_press("Job that ends in 5 s")
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("5 × guard"))

	# The job was ordered after the event, so it ends after that has begun.
	await _until(func() -> bool: return _text_of("%Events").contains("ends in 0:"))
	await _until(func() -> bool: return _text_of("%Events").contains(": 5 points\n"))
	assert_string_contains(_text_of("%Events"), "5 points for 20 planks, reached")
	_press("Sleep 1 hour")
	await _until(func() -> bool: return _text_of("%Events") == "none")


func test_claims_a_tier_of_an_event() -> void:
	await _until(func() -> bool: return _texts_in("%EventClaims") == "Rewards waiting: 0")
	_press("Event for 30 s")
	await _until(func() -> bool: return _text_of("%Events").contains("begins in"))
	_press("Job that ends in 5 s")
	await _until(func() -> bool: return _text_of("%Events").contains("ends in 0:"))
	await _until(func() -> bool: return _texts_in("%EventClaims") == "Rewards waiting: 1")
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")

	_press_in("%EventClaims", 0)
	await _until(func() -> bool: return _text_of("%News").contains("You got 20 planks."))
	await _until(func() -> bool: return _text_of("%Events").contains("20 planks, claimed"))
	assert_eq(_texts_in("%EventClaims"), "Rewards waiting: 0")
	assert_false(_can_press_shown("%EventClaims"))


func test_shows_the_player_in_the_ranking_of_an_event() -> void:
	await _until(func() -> bool: return _texts_in("%EventClaims") == "Rewards waiting: 0")
	_press("Event for 30 s")
	await _until(func() -> bool: return _texts_in("%EventPlaces").contains("2. Bob: 3 points"))
	assert_eq(
		_texts_in("%EventPlaces"), "Ranking of building-spree\n1. Ada: 12 points\n2. Bob: 3 points"
	)
	_press("Job that ends in 5 s")
	await _until(func() -> bool: return _text_of("%Events").contains("ends in 0:"))
	await _until(func() -> bool: return _text_of("%News").contains("5 × guard trained."))
	await _until(func() -> bool: return _texts_in("%EventClaims") == "Rewards waiting: 1")

	# With this order, the server saves what the player has scored.
	_press_in("%EventClaims", 0)
	await _until(func() -> bool: return _texts_in("%EventPlaces").contains("(you): 5 points"))
	assert_string_contains(_texts_in("%EventPlaces"), "3. Bob: 3 points")
	assert_false(_can_press_shown("%EventPlaces"), "there are no more places")
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")


func test_the_ranking_of_an_event_that_is_gone_outlives_a_new_pack() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	_press("Event for 30 s")
	await _until(func() -> bool: return _texts_in("%EventPlaces").contains("2. Bob: 3 points"))
	_press("Sleep 1 hour")
	var title := "Ranking of building-spree, final\n"
	await _until(func() -> bool: return _texts_in("%EventPlaces").begins_with(title))
	assert_eq(_text_of("%Events"), "none")
	_press("Raise a price")
	await _until_the_pack_is_new()

	await _until(func() -> bool: return _texts_in("%EventPlaces").contains("2. Bob: 3 points"))
	assert_true(_texts_in("%EventPlaces").begins_with(title))


func test_shows_a_prize_and_claims_it() -> void:
	await _until(func() -> bool: return _texts_in("%Prizes") == "Prizes waiting: 0")
	_press("Prize for 1 min")
	await _until(func() -> bool: return _texts_in("%Prizes").begins_with("Prizes waiting: 1"))
	assert_string_contains(
		_texts_in("%Prizes"),
		"Place 1 in building-spree: 5 gems, 300 wood, 1 × speed-up, no room for 10"
	)
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")

	_press_shown("%Prizes", "Claim")
	assert_false(_can_press("%Prizes", "Claim"), "one tap is enough")
	await _until(func() -> bool: return _text_of("%News").contains("You got 5 gems, 19"))
	assert_eq(_texts_in("%Prizes"), "Prizes waiting: 0")


## Until the server has decided about one, nobody knows how much room is left for the other.
func test_claims_one_prize_after_the_other() -> void:
	await _until(func() -> bool: return _texts_in("%Prizes") == "Prizes waiting: 0")
	_press("Prize for 1 min")
	_press("Prize for 1 min")
	await _until(func() -> bool: return _texts_in("%Prizes").begins_with("Prizes waiting: 2"))
	_press_shown("%Prizes", "Claim")
	var buttons := screen.get_node("%Prizes").find_children("*", "Button", true, false)
	assert_eq(
		buttons.map(func(button: Button) -> bool: return button.disabled), [true, true] as Array
	)
	await _until(func() -> bool: return _text_of("%News").contains("You got 5 gems, "))
	assert_true(_can_press("%Prizes", "Claim"))
	assert_string_contains(_texts_in("%Prizes"), "no room for 300 wood")


func test_the_ranking_of_an_event_brings_a_prize() -> void:
	await _until(func() -> bool: return _texts_in("%Prizes") == "Prizes waiting: 0")
	_press("Event for 30 s")
	await _until(func() -> bool: return _text_of("%Events").contains("begins in"))
	_press("Job that ends in 5 s")
	await _until(func() -> bool: return _text_of("%Events").contains("ends in 0:"))
	await _until(func() -> bool: return _text_of("%Events").contains(": 5 points\n"))
	_press("Sleep 1 hour")
	await _until(
		func() -> bool:
			return _texts_in("%Prizes").contains("Place 2 in building-spree: 100 wood, ")
	)


func test_says_what_a_prize_is_for() -> void:
	var prize := FourXPrize.new()
	prize.kind = FourXPrize.EVENT_PLACE
	prize.details = {"templateId": "sprint", "rank": null, "allianceRank": 2.0}
	prize.reward.resources = {"food": 20}
	assert_eq(Wording.prize(prize, INF), "Place 2 of your alliance in sprint: 20 food")
	prize.details.rank = 1.0
	assert_string_starts_with(Wording.prize(prize, 5), "Place 1 and Place 2 of your alliance in")
	prize.kind = "season.won"
	assert_eq(Wording.prize(prize, 5), "season.won: 20 food, 0:05 left")


func test_says_what_a_place_is_like() -> void:
	var place := FourXRankingEntry.new()
	place.rank = 7
	place.points = 30
	assert_eq(Wording.place(place), "7. …: 30 points")
	place.name = "Ada"
	place.alliance_tag = "EB"
	place.is_own = true
	assert_eq(Wording.place(place), "7. [EB] Ada (you): 30 points")


func test_says_in_what_state_an_event_is() -> void:
	var event := FourXEvent.new()
	event.template_id = "sprint"
	event.points = 7
	event.state = FourXEvent.ENDED
	assert_eq(Wording.event(event, 60), "sprint, over, pays in 1:00: 7 points")
	event.state = FourXEvent.UPCOMING
	event.missing = [FourXMissing.new("PREREQUISITE_NOT_MET")]
	event.missing[0].any_of = [
		FourXLevelRequirement.new(FourXLevelRequirement.BUILDING, "farm", 3, 1)
	]
	assert_eq(Wording.event(event, 5), "sprint, begins in 0:05: 7 points. Missing: farm level 3")


func test_shows_the_wounded() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_eq(_text_of("%Hospital"), "No hospital, so whoever falls is dead")
	assert_true(_is_on_screen("%Units", "guard, 0 at home"))

	_press("3 wounded")
	await _until(func() -> bool: return _is_on_screen("%Units", "guard, 0 at home, 3 wounded"))
	assert_eq(_text_of("%Hospital"), "Hospital: 3 wounded, holds 25")
	assert_true(_is_on_screen("%Units", "archer, 0 at home"))
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")


func test_heals_the_wounded() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_false(_has_a_row("%Healing"))

	_press("3 wounded")
	await _until(func() -> bool: return _is_on_screen("%Healing", "guard, 3 wounded"))
	assert_true(_has_a_row("%Healing"))
	assert_true(_is_on_screen("%Healing", "Costs 10 food, 0:02"))
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")
	_press("Heal")
	await _until(func() -> bool: return _text_of("%Jobs").begins_with("healing 1 × guard"))
	assert_eq(_text_of("%Hospital"), "Hospital: 2 wounded, 1 being healed, holds 25")
	assert_true(_is_on_screen("%Healing", "Missing: a free queue"))

	_press("Sleep 1 hour")
	await _until(func() -> bool: return _text_of("%News").contains("1 × guard healed."))
	assert_true(_is_on_screen("%Units", "guard, 1 at home, 2 wounded"))


func test_has_words_for_the_hospital() -> void:
	var folder := FourXPackFolder.new("res://samples/base_screen/pack")
	var server := FourXFakeServer.new(folder)
	server.add_healing("guard", 2, 60)
	var client := FourXClient.new(server, folder)
	add_child_autofree(client)
	await client.sign_in()
	assert_eq(Wording.hospital(client), "Hospital: 0 wounded, 2 being healed, holds 0")

	var few: Array[FourXMissing] = [FourXMissing.new("INSUFFICIENT_WOUNDED", "guard", 4, 3)]
	assert_eq(Wording.missing(few), "Missing: only 3 wounded")


func test_shows_an_inbox() -> void:
	await _until(func() -> bool: return _texts_in("%Reports") == "New: 0")
	_press_in("%DailyReward", 0)
	await _until(func() -> bool: return _texts_in("%Reports").contains("Daily reward, day 1"))
	assert_string_starts_with(_texts_in("%Reports"), "New: 1")
	assert_string_contains(_text_of("%News"), "New report: ")
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")

	_press_shown("%Reports", "Mark as read")
	assert_string_starts_with(_texts_in("%Reports"), "New: 0")


func test_marks_all_reports_as_read() -> void:
	await _until(func() -> bool: return _texts_in("%Reports") == "New: 0")
	_press_in("%DailyReward", 0)
	await _until(func() -> bool: return _texts_in("%Reports").begins_with("New: 1"))
	_press_shown("%Reports", "Mark all as read")
	assert_string_starts_with(_texts_in("%Reports"), "New: 0")
	_press("New player")
	await _until(func() -> bool: return _texts_in("%Reports") == "New: 0")


func test_has_words_for_every_report() -> void:
	var report := FourXReport.new()
	report.kind = FourXReport.PURCHASE
	report.payload = {"offerId": "harvest-deal"}
	report.reward.resources = {"food": 20}
	assert_eq(Wording.report(report), "1970-01-01 00:00:00  Bought harvest-deal and got 20 food")
	report.kind = FourXReport.QUEST
	report.payload = {"questId": "daily-work"}
	assert_string_ends_with(Wording.report(report), "Not claimed in daily-work: 20 food")
	report.kind = FourXReport.EVENT
	report.payload = {"templateId": "building-spree"}
	assert_string_ends_with(Wording.report(report), "Not claimed in building-spree: 20 food")
	report.kind = FourXReport.VIP_LEVEL
	report.payload = {"level": 2.0}
	assert_string_ends_with(Wording.report(report), "  VIP level 2")
	report.kind = FourXReport.VIP_DAILY_REWARD
	assert_string_ends_with(Wording.report(report), "  Got 20 food for VIP level 2")
	report.kind = "moon.landed"
	assert_string_ends_with(Wording.report(report), "  moon.landed")


func test_shows_both_chats_and_writes_in_them() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_eq(_texts_in("%Chats").split("\n")[0], "World", "it is closed")
	for box: int in 2:
		var buttons := screen.get_node("%Chats").get_child(box).find_children(
			"*", "Button", true, false
		)
		var open: Button = buttons[1]
		assert_eq(open.text, "Open")
		open.pressed.emit()
	await _until(func() -> bool: return _texts_in("%Chats").contains("World: nobody has written"))
	await _until(func() -> bool: return _texts_in("%Chats").contains("Alliance: you are in none"))
	assert_string_contains(_texts_in("%Chats"), "Missing: an alliance, hall level 2")
	_press("Alliance")
	await _until(
		func() -> bool: return _texts_in("%Chats").contains("Alliance: nobody has written")
	)
	assert_string_contains(_texts_in("%Chats"), "Missing: hall level 2")
	_press("Somebody writes")
	await _until(func() -> bool: return _texts_in("%Chats").contains("Ada\nHello friends, no. 1"))
	await _until(func() -> bool: return _texts_in("%Chats").contains("Ada\nHello world, no. 1"))

	var fields := screen.get_node("%Chats").find_children("*", "LineEdit", true, false)
	var field: LineEdit = fields[0]
	field.text = "a".repeat(201)
	await _until(func() -> bool: return _texts_in("%Chats").contains("Missing: 1 characters fewer"))
	field.text = "Good morning"
	field.text_submitted.emit(field.text)
	await _until(func() -> bool: return _texts_in("%Chats").contains("(you)\nGood morning"))
	assert_eq(field.text, "")
	assert_string_contains(_texts_in("%Chats"), "seconds of patience")
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")


func test_lets_the_player_come_back_from_another_phone() -> void:
	await _until(func() -> bool: return _text_of("%Status") == "Online")

	_press("Play on another phone")
	await _until(func() -> bool: return _text_of("%Status").contains("on another phone"))
	assert_false(_is_shown("%Base"))

	_press("Try again")
	await _until(func() -> bool: return _text_of("%Status") == "Online")
	assert_true(_is_shown("%Base"))


func test_deletes_the_account_and_keeps_it_after_all() -> void:
	await _until(func() -> bool: return _texts_in("%Account").begins_with("Your id: "))
	_press("Delete the account")
	assert_string_contains(_text_of("%News"), "This deletes your base")
	_press("Yes, delete everything")
	await _until(func() -> bool: return _text_of("%Status").contains("will be deleted"))
	assert_false(_is_shown("%Base"))

	_press("Try again")
	await _until(func() -> bool: return _texts_in("%Account").contains("deleted in 335:59:"))
	assert_lt(_width_needed(), _width_of_the_window(), "the page still fits")
	_press("Keep the account")
	await _until(func() -> bool: return _text_of("%News").contains("You keep your account."))
	assert_false(_texts_in("%Account").contains("deleted"))


func test_starts_over_when_the_day_comes_while_playing() -> void:
	await _until(func() -> bool: return _texts_in("%Account").begins_with("Your id: "))
	_press("Delete the account")
	_press("Yes, delete everything")
	await _until(func() -> bool: return _text_of("%Status").contains("will be deleted"))
	_press("Try again")
	await _until(func() -> bool: return _texts_in("%Account").contains("deleted in 335:59:"))

	_press("Sleep 15 days")
	await _until(func() -> bool: return _text_of("%Status") == "Your account was deleted.")
	_press("Start over")
	await _until(func() -> bool: return _texts_in("%Account").begins_with("Your id: "))
	assert_false(_texts_in("%Account").contains("deleted"))


func test_says_that_the_account_was_deleted_and_starts_over() -> void:
	await _until(func() -> bool: return _texts_in("%Account").begins_with("Your id: "))
	var old_id := _texts_in("%Account")
	_press("Delete the account")
	_press("Yes, delete everything")
	await _until(func() -> bool: return _text_of("%Status").contains("will be deleted"))

	_press("Sleep 15 days")
	_press("Try again")
	await _until(func() -> bool: return _text_of("%Status") == "Your account was deleted.")
	assert_false(_is_shown("%Base"))
	_press("Start over")
	await _until(func() -> bool: return _texts_in("%Account").begins_with("Your id: "))
	assert_ne(_texts_in("%Account"), old_id)


func _building_bonus(level: Dictionary) -> FourXBuildingBonus:
	return FourXBuildingBonus.new(JsonRecord.of(level, "", []), true)


## The client reads its files one after the other, each as slow as on a phone.
func _until_the_pack_is_new() -> void:
	var is_told := func() -> bool: return _text_of("%News").contains("The server has a new pack")
	var has_come: bool = await wait_until(is_told, 3 * LONGEST_WAIT_SECONDS)
	assert_true(has_come)


func _until(is_so: Callable) -> void:
	var has_come: bool = await wait_until(is_so, LONGEST_WAIT_SECONDS)
	assert_true(has_come)


func _text_of(label_name: String) -> String:
	var label: Label = screen.get_node(label_name)
	return label.text


## Everything that is written in a part of the screen.
func _texts_in(part_name: String) -> String:
	var texts: PackedStringArray = []
	for label: Label in screen.get_node(part_name).find_children("*", "Label", true, false):
		texts.append(label.text)
	for choice: OptionButton in screen.get_node(part_name).find_children(
		"*", "OptionButton", true, false
	):
		texts.append(choice.text)
	return "\n".join(texts)


## Everything that is written in the building's row with this title.
func _texts_in_row(title: String) -> String:
	for row: Node in screen.get_node("%Buildings").get_children():
		var texts: PackedStringArray = []
		for label: Label in row.find_children("*", "Label", true, false):
			texts.append(label.text)
		if title in texts:
			return "\n".join(texts)

	return ""


func _width_needed() -> float:
	var page: Control = screen.get_node("Margin")
	return page.get_combined_minimum_size().x


func _width_of_the_window() -> float:
	return ProjectSettings.get_setting("display/window/size/viewport_width")


func _is_shown(control_name: String) -> bool:
	var control: Control = screen.get_node(control_name)
	return control.visible


func _is_on_screen(container_name: String, text: String) -> bool:
	return screen.get_node(container_name).find_children("*", "Label", true, false).any(
		func(label: Label) -> bool: return label.text == text
	)


## Whether a part of the screen shows any of its rows.
func _has_a_row(part_name: String) -> bool:
	return screen.get_node(part_name).get_children().any(
		func(row: Control) -> bool: return row.visible
	)


## Presses the first button that says `text`.
func _press(text: String) -> void:
	for button: Button in screen.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return

	fail_test("There is no button %s." % text)


## Presses the button of a row in a part of the screen.
func _press_in(part_name: String, row: int) -> void:
	var rows := screen.get_node(part_name).get_children()
	for button: Button in rows[row].find_children("*", "Button", true, false):
		if button is not OptionButton:
			button.pressed.emit()


## Whether the first button in a part of the screen that says `text` isn't disabled.
func _can_press(part_name: String, text: String) -> bool:
	for button: Button in screen.get_node(part_name).find_children("*", "Button", true, false):
		if button.text == text:
			return not button.disabled

	return false


func _can_press_shown(part_name: String) -> bool:
	return screen.get_node(part_name).find_children("*", "Button", true, false).any(
		func(button: Button) -> bool: return button.is_visible_in_tree()
	)


## Presses the first button in a part of the screen that says `text` and can be seen.
func _press_shown(part_name: String, text: String) -> void:
	for button: Button in screen.get_node(part_name).find_children("*", "Button", true, false):
		if button.text == text and button.is_visible_in_tree():
			button.pressed.emit()
			return

	fail_test("No button %s can be seen." % text)
