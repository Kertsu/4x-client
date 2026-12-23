extends "scenario_test.gd"
## The chances of random rewards, and how long it is until a guaranteed one.

const PackInMemory := preload("res://tests/support/pack_in_memory.gd")


func pack_folder() -> String:
	return "res://tests/content_with_drops"


func test_tells_the_chances_and_the_rewards() -> void:
	await _start_with_items()
	assert_eq(
		await _chances_of("golden-egg"),
		{"treasure": 10.0, "eggs": 20.0, "dust": 60.0, "nothing": 10.0}
	)
	var chances := client.drops.chances_of("golden-egg")
	assert_eq(chances[0].reward.resources, {"gems": 7})
	assert_eq(chances[1].reward.items, {"silver-egg": 2, "crown": 1})
	assert_eq(chances[3].reward.items, {})
	assert_eq(client.drops.guaranteed_in("golden-egg"), 0)
	assert_eq(await _chances_of("pebble"), {"stone": 100.0})


## Their sum is just below the most that the engine takes. The whale has exactly half of the last
## decimal.
func test_rounds_the_chances_of_the_greatest_weights() -> void:
	await _start_with_items()
	assert_eq(await _chances_of("pearl"), {"whale": 0.0001, "herring": 33.3333, "sardine": 66.6666})
	assert_eq(client.drops.chances_of("pearl")[0].reward.resources, {"gems": 900_719_925_474})


func test_says_why_there_are_no_chances() -> void:
	await _start_with_items()
	for item_id: String in ["silver-egg", "black-key"]:
		assert_eq(await _chances_of(item_id), {})
		assert_true(client.drops.is_known(item_id))
		assert_eq(client.drops.refusal_of(item_id), "ODDS_HIDDEN")
		assert_eq(client.drops.guaranteed_in(item_id), 0)

	# The game has a table that the server's pack has lost.
	var ghost := {"id": "ghost", "effect": {"type": "drop", "drop": "a lost/table"}}
	var kinds := {"resources": [], "buildings": [], "items": [ghost]}
	client.free()
	client = FourXClient.new(line, PackInMemory.new(kinds), sessions, clock)
	add_child_autofree(client)
	assert_true((await client.sign_in()).ok)
	assert_eq(await _chances_of("ghost"), {})
	assert_eq(client.drops.refusal_of("ghost"), "UNKNOWN_DROP")


func test_counts_down_to_the_guarantee_with_every_opening() -> void:
	await _start_with_items()
	await _look_at("red-ticket")
	assert_eq(_guaranteed_entries("red-ticket"), ["star", "moon"])
	assert_eq(_left(["red-ticket", "blue-ticket"]), [4, 4])

	await fix_rolls([50, 50])
	await client.use_item("red-ticket", 2)
	assert_eq(_left(["red-ticket", "blue-ticket"]), [2, 4], "each item has a count of its own")
	await fix_rolls([50])
	await client.use_item("red-ticket")
	assert_eq(_left(["red-ticket"]), [1], "the next one")
	await fix_rolls([0])
	await client.use_item("red-ticket")
	assert_eq(_left(["red-ticket"]), [4])

	# A lucky one starts it again, too.
	await fix_rolls([50, 0, 50])
	await client.use_item("blue-ticket", 3)
	assert_eq(_left(["red-ticket", "blue-ticket"]), [4, 3])


func test_items_that_share_a_count_bring_each_other_closer() -> void:
	await _start_with_items()
	await _look_at("iron-key")
	assert_eq(_left(["iron-key", "copper-key", "gold-key"]), [3, 3, 0])
	await _look_at("gold-key")
	assert_eq(_left(["gold-key"]), [3])

	await fix_rolls([5, 5, 0])
	await client.use_item("copper-key")
	assert_eq(_left(["iron-key", "copper-key", "gold-key"]), [2, 2, 3])
	await client.use_item("iron-key")
	assert_eq(_left(["iron-key", "copper-key"]), [1, 1])
	await client.use_item("copper-key")
	assert_eq(_left(["iron-key", "copper-key"]), [3, 3])


func test_is_right_after_an_opening_whose_answer_gets_lost() -> void:
	await _start_with_items()
	await _look_at("red-ticket")
	await fix_rolls([50, 50])
	line.lost_answers = 1
	start(client.use_item.bind("red-ticket", 2))
	await pass_time(4)
	assert_true(results[0].ok)
	assert_eq(_left(["red-ticket"]), [2])


func test_knows_the_count_after_a_restart() -> void:
	await _start_with_items()
	await fix_rolls([50])
	await client.use_item("red-ticket")
	assert_eq(line.sent_to("/drops"), [], "nobody has asked")

	restart()
	await client.sign_in()
	assert_eq(_left(["red-ticket"]), [0])
	assert_false(client.drops.is_known("red-ticket"))
	await _look_at("red-ticket")
	assert_eq(_left(["red-ticket"]), [3])


## Lets the client find out everything about an item.
func _look_at(item_id: String) -> void:
	# The first answer says whether there is a count to ask for.
	for read: int in 2:
		client.drops.is_known(item_id)
		await pass_time(0)
	assert_true(client.drops.is_known(item_id))


func _chances_of(item_id: String) -> Dictionary[String, float]:
	await _look_at(item_id)
	var percents: Dictionary[String, float] = {}
	for chance: FourXChance in client.drops.chances_of(item_id):
		percents[chance.entry_id] = chance.percent
	return percents


func _guaranteed_entries(item_id: String) -> Array[String]:
	var ids: Array[String] = []
	for chance: FourXChance in client.drops.chances_of(item_id):
		if chance.is_guaranteed:
			ids.append(chance.entry_id)
	return ids


func _left(item_ids: Array[String]) -> Array[int]:
	var left: Array[int] = []
	for item_id: String in item_ids:
		left.append(client.drops.guaranteed_in(item_id))
	return left
