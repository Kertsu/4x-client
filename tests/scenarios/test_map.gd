extends "scenario_test.gd"
## What players see of each other on the map.
##
## The map in `tests/content/` is 5 × 5 tiles with room for two bases, and what the pack puts on it
## is on its diagonal. Which base gets which place is up to chance, and `transcript.gd` says why
## that doesn't matter.


func test_a_full_map_has_no_room_for_a_new_player() -> void:
	await client.sign_in()
	await join().client.sign_in()
	var third := join()
	assert_eq((await third.client.sign_in()).reason, "MAP_FULL")
	assert_eq((await third.client.sign_in()).reason, "MAP_FULL")

	restart()
	assert_true((await client.sign_in()).ok, "who has a base comes back")
