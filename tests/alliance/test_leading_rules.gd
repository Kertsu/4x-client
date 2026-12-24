extends GutTest

const LeadingRules := preload("res://addons/4x_client/alliance/leading_rules.gd")


func test_a_description_can_be_empty_and_has_a_longest_length() -> void:
	for text: String in ["", " \n ", "a".repeat(500)]:
		assert_eq(_described(LeadingRules.missing_for_describing(true, text)), [])
	assert_eq(
		_described(LeadingRules.missing_for_describing(true, "a".repeat(501))),
		[["DESCRIPTION_TOO_LONG", 501, 500]]
	)


## Like the engine, which counts as JavaScript does.
func test_an_emoji_counts_as_two() -> void:
	assert_eq(_described(LeadingRules.missing_for_describing(true, "😀".repeat(250))), [])
	assert_eq(_described(LeadingRules.missing_for_describing(true, "木".repeat(500))), [])
	assert_eq(
		_described(LeadingRules.missing_for_describing(true, "a" + "😀".repeat(250))),
		[["DESCRIPTION_TOO_LONG", 501, 500]]
	)


func test_who_leads_comes_before_the_length() -> void:
	assert_eq(
		_described(LeadingRules.missing_for_describing(false, "a".repeat(501))),
		[["NOT_PERMITTED", 0, 0], ["DESCRIPTION_TOO_LONG", 501, 500]]
	)


func _described(missing: Array[FourXMissing]) -> Array:
	return missing.map(
		func(entry: FourXMissing) -> Array: return [entry.reason, entry.needed, entry.available]
	)
