extends GutTest

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")

var problems: Array[String]


func before_each() -> void:
	problems = []


func test_reads_fields_with_their_types() -> void:
	var record := _read(
		(
			'{"name": "a", "count": 3, "on": true, "at": "2026-01-01T00:00:01.500Z",'
			+ '"cost": {"food": 1.5}, "units": {"guard": 2}, "levels": [{"cost": {}}, {"cost": {}}]}'
		)
	)

	assert_eq(record.text("name"), "a")
	assert_eq(record.whole_number("count"), 3)
	assert_true(record.flag("on"))
	assert_eq(record.moment_ms("at"), 1_767_225_601_500)
	assert_eq(record.numbers("cost"), {"food": 1.5})
	assert_eq(record.whole_numbers("units"), {"guard": 2})
	assert_eq(record.records("levels").size(), 2)
	assert_eq(problems, [])


func test_gives_the_value_for_a_field_that_may_be_missing() -> void:
	var record := _read('{"cap": null}')

	assert_eq(record.number("cap", INF), INF)
	assert_eq(record.number("starting", 0), 0.0)
	assert_eq(record.numbers("cost", {}), {})
	assert_false(record.flag("premium", false))
	assert_eq(problems, [])


func test_notes_every_field_that_is_missing_or_wrong_with_its_place() -> void:
	var record := _read('{"levels": [{"cost": {"food": "much"}}, 7], "at": "soon"}')
	var levels := record.records("levels")
	levels[0].numbers("cost")
	levels[0].whole_number("buildSeconds")
	record.text("id")
	record.moment_ms("at")

	assert_eq(
		problems,
		[
			"levels[1] should be an object",
			"levels[0].cost.food should be a number",
			"levels[0].buildSeconds should be a number",
			"id should be a text",
			"at should be a moment in UTC",
		]
	)


func test_reads_a_field_of_the_wrong_type_as_empty() -> void:
	var record := _read('{"name": 7, "count": "seven", "list": {}, "record": []}')

	assert_eq(record.text("name"), "")
	assert_eq(record.number("count"), 0.0)
	assert_eq(record.list("list"), [])
	assert_eq(record.record("record").names(), [])
	assert_eq(problems.size(), 4)


func test_notes_a_document_that_is_no_object() -> void:
	_read("[1, 2]")
	assert_eq(problems, ["it should be an object"])


func _read(json: String) -> JsonRecord:
	return JsonRecord.of(JSON.parse_string(json), "", problems)
