extends GutTest
## What a game gets to know about an opening, from what the server answers.


func test_has_what_came_up_and_what_the_base_got() -> void:
	var opening := _open(
		{
			"drop": "egg",
			"entries": [{"entryId": "rare", "times": 1}, {"entryId": "dust", "times": 9}],
			"reward": {"resources": {"food": 299.75, "gems": 2}, "items": {"key": 3}},
		}
	)

	assert_true(opening.ok)
	assert_eq(opening.entries, {"rare": 1, "dust": 9})
	assert_eq(opening.entries.keys(), ["rare", "dust"], "in the order of the table")
	assert_eq(opening.reward.resources, {"food": 299, "gems": 2})
	assert_eq(opening.reward.items, {"key": 3})
	assert_eq(opening.debt_paid, {})


func test_says_what_paid_a_debt() -> void:
	var reward := {"resources": {"food": 20}, "items": {}, "debtPaid": {"food": 80.5, "gems": 1}}
	var opening := _open({"entries": [{"entryId": "dust", "times": 1}], "reward": reward})

	assert_eq(opening.debt_paid, {"food": 80, "gems": 1})
	assert_eq(opening.reward.resources, {"food": 20})


func test_leaves_out_what_is_less_than_one() -> void:
	var reward := {"resources": {"food": 0.25, "gems": 1}, "debtPaid": {"food": 0.75}}
	var opening := _open({"entries": [{"entryId": "dust", "times": 1}], "reward": reward})

	assert_eq(opening.reward.resources, {"gems": 1})
	assert_eq(opening.debt_paid, {})


func test_an_entry_can_give_nothing() -> void:
	var opening := _open({"entries": [{"entryId": "nothing", "times": 2}], "reward": {}})

	assert_true(opening.ok)
	assert_eq(opening.entries, {"nothing": 2})
	assert_eq(opening.reward.resources, {})


func test_is_empty_when_nothing_was_opened() -> void:
	for answer: Dictionary in [{}, {"opened": null}, {"id": "a base"}]:
		var opening := FourXOpening.of(FourXResult.success(), answer)
		assert_true(opening.ok)
		assert_eq(opening.entries, {})
		assert_eq(opening.reward.items, {})


func test_keeps_why_it_was_refused() -> void:
	var opening := FourXOpening.of(FourXResult.refusal("SOME_CODE", "in a log"), {})

	assert_false(opening.ok)
	assert_eq([opening.reason, opening.message], ["SOME_CODE", "in a log"])


## Such as when the base in the same answer can't be read.
func test_a_refusal_has_nothing_of_what_was_opened() -> void:
	var opened := {"entries": [{"entryId": "dust", "times": 1}], "reward": {"items": {"key": 1}}}
	var refusal := FourXResult.refusal(FourXResult.ANSWER_UNREADABLE)
	var opening := FourXOpening.of(refusal, {"opened": opened})

	assert_false(opening.ok)
	assert_eq([opening.entries, opening.reward.items], [{}, {}])


func test_has_nothing_of_an_answer_it_can_not_read() -> void:
	var entries := [{"entryId": "dust", "times": "often"}]
	var opening := _open({"entries": entries, "reward": {"items": {"key": 1}}})

	assert_false(opening.ok)
	assert_eq(opening.reason, FourXResult.ANSWER_UNREADABLE)
	assert_string_contains(opening.message, "times")
	assert_eq([opening.entries, opening.reward.items], [{}, {}])


func _open(opened: Dictionary) -> FourXOpening:
	return FourXOpening.of(FourXResult.success(), {"opened": opened})
