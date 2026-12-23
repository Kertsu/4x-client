extends GutTest
## What the client makes of the text that comes back.

const Answer := preload("res://addons/4x_client/connection/answer.gd")


func test_takes_an_object_as_it_is() -> void:
	assert_eq(Answer.of(200, '{"list": "a"}').body, {"list": "a"})


func test_takes_a_list_too() -> void:
	var answer := Answer.of(200, '[{"drop": "egg"}]')
	assert_true(answer.is_ok())
	assert_eq(answer.body, {Answer.LIST: [{"drop": "egg"}]})
	assert_eq(Answer.of(200, "[]").body, {Answer.LIST: []})


## Such as the page where a hotel wants a room number. The request is sent again.
func test_anything_else_decides_nothing() -> void:
	for text: String in ["<html>", "", '"words"', "7", "null"]:
		var answer := Answer.of(200, text)
		assert_false(answer.is_final(), text)
		assert_eq(answer.body, {})
