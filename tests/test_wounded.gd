extends "support/client_test.gd"
## The wounded as a game sees them, in states of the fake server. What fights do to them is in the
## scenarios.


func pack_folder() -> String:
	return "res://tests/content_with_hospital"


func before_each() -> void:
	super()
	line.has_doorbell = true


func test_there_are_none_before_signing_in_and_after_signing_out() -> void:
	server.set_level("hospital", 1)
	server.set_wounded("guard", 2)
	assert_eq(_answers(), [0, 0])
	await client.sign_in()
	assert_eq(_answers(), [2, 5])
	client.sign_out()
	assert_eq(_answers(), [0, 0])


func test_a_unit_that_nobody_knows_has_none() -> void:
	await client.sign_in()
	assert_eq([client.wounded_of("dragon"), client.wounded_of("")], [0, 0])


func test_the_fake_server_can_have_more_than_there_is_room_for() -> void:
	await client.sign_in()
	news.clear()
	server.set_wounded("guard", 7)
	assert_eq(_answers(), [7, 0], "without a hospital")
	assert_eq(news, ["changed"])
	server.set_level("hospital", 1)
	assert_eq(_answers(), [7, 5])
	server.set_wounded("guard", 0)
	assert_eq(_answers(), [0, 5])


func test_the_wounded_are_not_at_home_and_can_not_march() -> void:
	server.set_units("guard", 1)
	server.set_wounded("guard", 4)
	await client.sign_in()
	assert_eq([client.units_of("guard"), client.wounded_of("guard")], [1, 4])
	assert_eq(
		reasons(client.marches.missing_for_spawn("den", {"guard": 2})), ["INSUFFICIENT_UNITS"]
	)


## A game shows the wounded in the handler of the signal.
func test_the_wounded_are_there_when_a_march_is_told_to_be_home() -> void:
	server.set_level("hospital", 1)
	server.set_units("guard", 8)
	await client.sign_in()
	var seen: Array[int] = []
	var note := func(_march: FourXMarch) -> void: seen.append(client.wounded_of("guard"))
	client.marches.arrived.connect(note)
	client.marches.returned.connect(note)
	await client.marches.send_to_spawn("cave", {"guard": 8})
	clock.advance(6)
	assert_eq(seen, [0, 4])


## Without a connection nobody can say who was wounded.
func test_waits_for_the_server_to_say_who_is_wounded() -> void:
	server.set_level("hospital", 1)
	server.set_units("guard", 8)
	await client.sign_in()
	await client.marches.send_to_spawn("cave", {"guard": 8})
	line.is_cut = true
	clock.advance(30)
	assert_eq(_answers(), [0, 5])
	line.is_cut = false
	clock.advance(15)
	assert_eq(_answers(), [4, 5])


func _answers() -> Array[int]:
	return [client.wounded_of("guard"), client.hospital_capacity()]
