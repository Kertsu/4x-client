extends "scenario_test.gd"
## Another name for an alliance in a game without tags.


func pack_folder() -> String:
	return "res://tests/content_with_nodes"


func test_a_new_name_is_free_and_has_no_wait() -> void:
	await client.sign_in()
	assert_true((await client.alliance.found("The Hall")).ok)
	for new_name: String in ["New Hall", "new hall", "The Hall"]:
		assert_eq(client.alliance.missing_for_identity(new_name), [])
		assert_true((await client.alliance.change_identity(new_name)).ok)
		assert_eq([client.alliance.mine().name, client.alliance.mine().tag], [new_name, ""])

	assert_eq(reasons(client.alliance.missing_for_identity("New Hall", "NEW")), ["INVALID_TAG"])
	var result := await client.alliance.change_identity("New Hall", "NEW")
	assert_eq(result.reason, "INVALID_TAG")
	assert_eq(client.alliance.mine().name, "The Hall")
