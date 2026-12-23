extends "../support/client_test.gd"
## The drop tables of the fake server: its rolls by chance, and those that a game decides.

const FakeDrops := preload("res://addons/4x_client/fake/fake_drops.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

## The engine takes no heavier table.
const MOST_WEIGHT := 281_474_976_710_655


func pack_folder() -> String:
	return "res://tests/content_with_drops"


func test_rolls_by_the_weights() -> void:
	seed(68)
	server.set_items("golden-egg", 10_000)
	await client.sign_in()
	var entries := (await client.use_item("golden-egg", 10_000)).entries

	assert_eq(entries.keys(), ["treasure", "eggs", "dust", "nothing"])
	assert_between(entries["treasure"], 850, 1150)
	assert_between(entries["eggs"], 1800, 2200)
	assert_between(entries["dust"], 5750, 6250)
	assert_between(entries["nothing"], 850, 1150)


## Half of the rolls are above what fits into 32 bits.
func test_rolls_on_a_table_with_the_greatest_weights() -> void:
	seed(68)
	var half := MOST_WEIGHT / 2
	await _play_with([_entry("low", half), _entry("one", 1), _entry("high", half)])
	var entries := (await client.use_item("box", 10_000)).entries

	assert_eq(entries.keys(), ["low", "high"])
	assert_between(entries["low"], 4750, 5250)


func test_opens_ten_thousand_quickly_with_a_guarantee() -> void:
	server.set_items("red-ticket", 10_000)
	await client.sign_in()
	var before_ms := Time.get_ticks_msec()
	var entries := (await client.use_item("red-ticket", 10_000)).entries

	assert_lt(Time.get_ticks_msec() - before_ms, 1000)
	assert_gte(entries["star"] + entries["moon"], 2500)


## The engine writes every digit, and what a store took can be a hair less than a whole number.
func test_says_exactly_what_a_store_took() -> void:
	server.set_items("golden-egg", 1)
	server.decide_next_roll("golden-egg", "dust")
	await client.sign_in()
	server.set_amount("food", 700.0000000000001)

	assert_eq((await client.use_item("golden-egg")).reward.resources, {"food": 299})


func test_decides_rolls_one_after_the_other() -> void:
	server.set_items("golden-egg", 9)
	server.decide_next_roll("golden-egg", "treasure")
	await client.sign_in()
	server.decide_next_roll("golden-egg", "nothing")
	server.decide_next_roll("golden-egg", "eggs")

	assert_eq((await client.use_item("golden-egg", 2)).entries, {"treasure": 1, "nothing": 1})
	server._drops.next_numbers.append_array([5, 5])
	assert_eq((await client.use_item("golden-egg", 3)).entries, {"eggs": 1, "dust": 2})


func test_a_decided_roll_goes_before_the_guarantee_and_counts() -> void:
	server.set_items("iron-key", 9)
	await client.sign_in()
	# The third in a row without a jewel would be due.
	for roll: int in 4:
		server.decide_next_roll("iron-key", "rust")
	assert_eq((await client.use_item("iron-key", 4)).entries, {"rust": 4})
	assert_eq((await client.use_item("iron-key")).entries, {"jewel": 1})

	# This one starts the count again.
	server.decide_next_roll("iron-key", "rust")
	server.decide_next_roll("iron-key", "jewel")
	await client.use_item("iron-key", 2)
	server._drops.next_numbers.append_array([5, 5])
	assert_eq((await client.use_item("iron-key", 2)).entries, {"rust": 2})


func test_a_decided_roll_waits_for_its_own_item() -> void:
	server.set_items("golden-egg", 2)
	server.set_items("silver-egg", 1)
	server.set_items("red-ticket", 1)
	server.decide_next_roll("golden-egg", "treasure")
	server.decide_next_roll("red-ticket", "star")
	server.decide_next_roll("golden-egg", "eggs")
	await client.sign_in()

	assert_eq((await client.use_item("red-ticket")).entries, {"star": 1})
	assert_eq((await client.use_item("silver-egg")).entries, {"feather": 1})
	assert_eq((await client.use_item("golden-egg")).entries, {"treasure": 1})
	assert_eq((await client.use_item("golden-egg")).entries, {"eggs": 1})


func test_every_table_that_is_shared_has_a_count_of_its_own() -> void:
	server.set_items("iron-key", 2)
	server.set_items("gold-key", 3)
	await client.sign_in()
	server._drops.next_numbers.append_array([0, 0, 0, 0])

	assert_eq((await client.use_item("iron-key", 2)).entries, {"rust": 2})
	assert_eq((await client.use_item("gold-key", 2)).entries, {"dust": 2})
	assert_eq((await client.use_item("gold-key")).entries, {"bar": 1})


func test_decides_only_what_can_come_up() -> void:
	server.set_items("golden-egg", 1)
	server.decide_next_roll("golden-egg", "jewel")
	server.decide_next_roll("crown", "treasure")
	server.decide_next_roll("wand", "treasure")
	assert_push_error("The fake server's pack has no jewel to come out of golden-egg.")
	assert_push_error("The fake server's pack has no treasure to come out of crown.")
	assert_push_error("The fake server's pack has no treasure to come out of wand.")

	await client.sign_in()
	assert_true((await client.use_item("golden-egg")).ok)


func test_players_have_counts_and_decided_rolls_of_their_own() -> void:
	server.set_items("iron-key", 9)
	await client.sign_in()
	var other := add_player(server)
	server.set_items("iron-key", 9)
	await other.client.sign_in()
	server.set_items("iron-key", 9)
	server.decide_next_roll("iron-key", "jewel")

	server._drops.next_numbers.append_array([5, 5, 5])
	assert_eq((await client.use_item("iron-key", 2)).entries, {"rust": 2})
	assert_eq((await other.client.use_item("iron-key", 2)).entries, {"rust": 1, "jewel": 1})
	server._drops.next_numbers.clear()
	assert_eq((await client.use_item("iron-key")).entries, {"jewel": 1})


## Such as a folder made for the game, which leaves out what only servers have.
func test_says_that_the_table_is_missing() -> void:
	await _play_with(null)
	var opening := await client.use_item("box")

	assert_push_error("The fake server's pack has no drop table for box.")
	assert_eq(opening.reason, "UNKNOWN_DROP")
	assert_eq(client.items_of("box"), 10_000)


func test_says_what_it_can_not_read() -> void:
	await _play_with([{"id": "dust", "weight": "heavy", "reward": {}}])

	assert_push_error("drops[0].entries[0].weight should be a number")


## With the numbers that the engine's `chancePercent` gives.
func test_rounds_a_chance_half_up_like_the_engine() -> void:
	for sample: Array in [
		[1, 3, 33.3333],
		[2, 3, 66.6667],
		[1, 1, 100.0],
		[1, 7, 14.2857],
		[1, 2_000_000, 0.0001],
		[1, 2_000_001, 0.0],
		[3, 2_000_000, 0.0002],
		[1_999_999, 2_000_000, 100.0],
		[140_737_488_355, 281_474_976_710_655, 0.05],
		[140_737_488, 281_474_976_000_000, 0.0001],
		[140_737_487, 281_474_976_000_000, 0.0],
		[MOST_WEIGHT - 1, MOST_WEIGHT, 100.0],
		[MOST_WEIGHT / 2, MOST_WEIGHT, 50.0],
		[123_456_789_012_345, MOST_WEIGHT, 43.8607],
	]:
		var weight: int = sample[0]
		var total: int = sample[1]
		var percent: float = sample[2]
		assert_eq(FakeDrops.percent_of(weight, total), percent, "%d of %d" % [weight, total])


func test_counts_only_what_players_may_see() -> void:
	server.set_items("iron-key", 1)
	server.decide_next_roll("iron-key", "rust")
	await client.sign_in()
	await client.use_item("iron-key")

	assert_eq(
		server._drops.counts_to_view(server._base_now()),
		[
			{"drop": "wheel", "itemId": "red-ticket", "count": 0, "guaranteedIn": 4},
			{"drop": "wheel", "itemId": "blue-ticket", "count": 0, "guaranteedIn": 4},
			{"drop": "chest", "itemId": null, "count": 1, "guaranteedIn": 2},
			{"drop": "vault", "itemId": null, "count": 0, "guaranteedIn": 3},
		]
	)


func test_a_guarantee_that_was_passed_over_is_still_the_next_one() -> void:
	server.set_items("iron-key", 5)
	await client.sign_in()
	for roll: int in 5:
		server.decide_next_roll("iron-key", "rust")
	await client.use_item("iron-key", 5)

	var chest := server._drops.counts_to_view(server._base_now())[2]
	assert_eq(chest, {"drop": "chest", "itemId": null, "count": 5, "guaranteedIn": 1})


## Signs in on a server with 10,000 boxes and a table for them with these entries, or without one.
func _play_with(entries: Variant) -> void:
	var kinds := {
		"resources": [],
		"buildings": [],
		"items": [{"id": "box", "effect": {"type": "drop", "drop": "boxes"}}],
	}
	if entries != null:
		kinds["drops"] = [{"id": "boxes", "entries": entries}]
	server = FourXFakeServer.new(PackInMemory.new(kinds), clock)
	server.set_items("box", 10_000)
	line.switch_to(server)
	await client.sign_in()


func _entry(entry_id: String, weight: int) -> Dictionary:
	return {"id": entry_id, "weight": weight, "reward": {}}
