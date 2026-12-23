extends GutTest

const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")


func test_reads_and_writes_the_milliseconds() -> void:
	assert_eq(IsoTime.to_unix_ms("2026-01-01T00:00:00.000Z"), 1_767_225_600_000)
	assert_eq(IsoTime.to_unix_ms("2026-01-31T23:59:59.047Z"), 1_769_903_999_047)
	assert_eq(IsoTime.from_unix_ms(1_769_903_999_047), "2026-01-31T23:59:59.047Z")


func test_knows_the_one_form_the_engine_writes() -> void:
	assert_true(IsoTime.is_valid("2026-01-31T23:59:59.047Z"))

	for text: String in [
		"", "soon", "2026-01-31", "2026-01-31T23:59:59Z", "2026-01-31 23:59:59.047"
	]:
		assert_false(IsoTime.is_valid(text), text)


func test_reads_a_moment_as_a_pack_writes_it() -> void:
	for text: String in [
		"2026-01-31T12:00:00Z",
		"2026-01-31T12:00:00.0Z",
		"2026-01-31T14:30:00+02:30",
		"2026-01-30T23:00:00.000-13:00",
	]:
		assert_true(IsoTime.is_valid_in_pack(text), text)
		assert_eq(IsoTime.from_unix_ms(IsoTime.pack_to_unix_ms(text)), "2026-01-31T12:00:00.000Z")

	var exact := IsoTime.pack_to_unix_ms("2026-01-31T12:00:00.0479Z")
	assert_eq(IsoTime.from_unix_ms(exact), "2026-01-31T12:00:00.047Z")


func test_knows_what_a_pack_can_not_write() -> void:
	for text: String in ["", "soon", "2026-01-31", "2026-01-31T12:00:00", "2026-01-31T12:00Z"]:
		assert_false(IsoTime.is_valid_in_pack(text), text)
