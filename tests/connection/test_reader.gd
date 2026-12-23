extends GutTest

const Courier := preload("res://addons/4x_client/connection/courier.gd")
const HandClock := preload("res://tests/support/hand_clock.gd")
const Reader := preload("res://addons/4x_client/connection/reader.gd")
const ScriptedConnection := preload("res://tests/support/scripted_connection.gd")


## The player may have come back to the game, and by then the server may be well again.
func test_tries_a_read_that_keeps_failing_at_once_when_it_is_asked_again() -> void:
	var clock := HandClock.new()
	var connection := ScriptedConnection.new()
	var reader := Reader.new(Courier.new(connection, clock), clock)
	reader.path = "/broken"
	reader.read_again()
	for seconds: int in [1, 2, 4]:
		connection.answer(500, {"error": "INTERNAL"})
		clock.advance(seconds)
	connection.answer(500, {"error": "INTERNAL"})
	assert_eq(connection.sent.size(), 4)

	reader.read_again()
	assert_eq(connection.sent.size(), 5)
