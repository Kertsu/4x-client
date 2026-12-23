extends GutTest

const JsonText := preload("res://addons/4x_client/shared/json_text.gd")


func test_writes_control_characters_as_json_wants_them() -> void:
	assert_eq(JsonText.of("a\vb"), '"a\\u000bb"')
	assert_eq(JsonText.of("\v\v\\v\\\v"), '"\\u000b\\u000b\\\\v\\\\\\u000b"')
	assert_eq(JsonText.of("\u0001 \u001f"), '"\\u0001 \\u001f"')
	assert_eq(JsonText.of({"a\v": ["\v"]}), '{"a\\u000b":["\\u000b"]}')


func test_leaves_everything_else_as_it_is() -> void:
	for value: Variant in ['Žoë 𠮷 \\ " / \n\t\r\u007f', {"b": 1.5, "a": [null, true]}, "\\v", 7]:
		assert_eq(JsonText.of(value), JSON.stringify(value))
	assert_eq(JsonText.of(0.1 + 0.2, true), JSON.stringify(0.1 + 0.2, "", true, true))


func test_can_be_read_again() -> void:
	var text := ""
	for code: int in range(1, 0x100):
		text += String.chr(code) + "\\"

	var read: String = JSON.parse_string(JsonText.of(text))
	assert_eq(read, text)
