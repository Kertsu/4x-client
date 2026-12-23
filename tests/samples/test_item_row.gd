extends "../support/client_test.gd"
## The row of an item in the sample: which job a speed-up is for, how many are used, and what the
## player is told before.

const ItemRow := preload("res://samples/base_screen/item_row.gd")

var row: ItemRow


func before_each() -> void:
	super()
	for item_id: String in ["food-crate", "speed-up", "training-speed-up"]:
		server.set_items(item_id, 5)
	await client.sign_in()


func test_uses_as_many_as_the_player_wants() -> void:
	_show("food-crate")
	row._count.value = 2
	row._button.pressed.emit()

	assert_eq(client.items_of("food-crate"), 3)


func test_says_what_would_be_lost() -> void:
	_show("food-crate")
	row._count.value = 4
	assert_string_contains(row._cost.text, "1200 food, no room for 300")

	await client.upgrade("storehouse")
	_show("speed-up")
	assert_eq(row._cost.text, "Ends a job 0:04 sooner")
	row._count.value = 3
	assert_string_contains(row._cost.text, "0:02 too much")


func test_lists_only_the_jobs_an_item_is_for() -> void:
	await client.upgrade("farm")
	_show("speed-up")
	assert_eq(row._job_choice.item_count, 1)
	assert_eq(row._job_choice.selected, 0)

	_show("training-speed-up")
	assert_eq(row._job_choice.item_count, 0)


func test_speeds_up_research() -> void:
	await client.research("archery")
	_show("speed-up")
	assert_eq(row._job_choice.text, "archery to level 1")
	row._button.pressed.emit()
	assert_eq(client.time_left(client.researches()[0]), 56.0)

	_show("training-speed-up")
	assert_eq(row._job_choice.item_count, 0)


func test_speeds_up_healing() -> void:
	server.set_wounded("guard", 5)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await client.heal("guard", 5)
	_show("speed-up")
	assert_eq(row._job_choice.text, "healing 5 × guard")
	row._button.pressed.emit()
	assert_eq(client.time_left(client.healing()), 9.0)

	_show("training-speed-up")
	assert_eq(row._job_choice.item_count, 0)


func test_keeps_the_job_the_player_chose() -> void:
	await client.upgrade("storehouse")
	await client.upgrade("farm")
	_show("speed-up")
	row._job_choice.select(1)
	clock.advance(10)
	row.redraw()

	assert_eq(row._job_choice.item_count, 1)
	assert_eq(row._job_choice.text, "farm to level 2")


func test_a_late_tap_does_not_speed_up_another_job() -> void:
	await client.upgrade("storehouse")
	await client.upgrade("farm")
	_show("speed-up")
	assert_eq(row._job_choice.text, "storehouse to level 1")
	clock.advance(10)
	row.redraw()
	row._button.pressed.emit()

	assert_eq(client.items_of("speed-up"), 5)
	assert_eq(client.time_left(client.builds()[0]), 20.0)


func test_chooses_no_other_job_by_itself_when_more_of_them_end() -> void:
	server.set_level("barracks", 1)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await client.upgrade("storehouse")
	await client.upgrade("farm")
	await client.train("guard", 3)
	_show("speed-up")
	for seconds: float in [10, 5]:
		clock.advance(seconds)
		row.redraw()
	row._button.pressed.emit()

	assert_eq(row._job_choice.item_count, 1)
	assert_eq(client.items_of("speed-up"), 5)


func _show(item_id: String) -> void:
	row = ItemRow.new(client, item_id)
	add_child_autofree(row)
	row.redraw()
