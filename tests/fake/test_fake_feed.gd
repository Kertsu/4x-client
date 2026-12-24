extends "../support/client_test.gd"
## What is written to an alliance on the fake server, where the scenarios can't get.

const FakeFeed := preload("res://addons/4x_client/fake/fake_feed.gd")

const NOW_MS := 1_800_000_000_000


## On the engine nobody can write twice at one moment, but it would sort them like this.
func test_those_of_one_moment_are_sorted_by_their_id() -> void:
	var feed := FakeFeed.new()
	for id: String in ["b", "c", "a"]:
		feed.add("ada", id, NOW_MS, id)
	feed.add("ada", "older", NOW_MS - 1, "d")

	assert_eq(_texts(feed.page_to_view("hall")), ["c", "b", "a", "older"])
	var end := FakeFeed.Post.new("b", NOW_MS)
	assert_eq(_texts(feed.page_to_view("hall", end)), ["a", "older"])


func test_an_end_has_a_moment_and_an_id() -> void:
	var id := "12345678-1234-4123-8123-123456789abc"
	var end := FakeFeed.find_end("2027-01-15T08:00:00.000Z/" + id)
	assert_eq([end.posted_ms, end.id], [NOW_MS, id])
	for cursor: String in ["", "x", id, "2027-01-15T08:00:00.000Z/x", "today/" + id]:
		assert_null(FakeFeed.find_end(cursor))


## The end comes before the alliance, as on the engine.
func test_refuses_a_page_without_an_end() -> void:
	server = FourXFakeServer.new(FourXPackFolder.new("res://tests/content_with_ranks"), clock)
	var ada := server.add_player("Ada")
	assert_eq(server._alliances.problem_with_reading(ada, "x"), "BAD_REQUEST")
	assert_eq(server._alliances.problem_with_reading(ada, ""), "NOT_IN_ALLIANCE")


func test_lets_any_member_write() -> void:
	server = FourXFakeServer.new(FourXPackFolder.new("res://tests/content_with_ranks"), clock)
	var ada := server.add_player("Ada")
	var bob := server.add_player("Bob")
	server.set_alliance(bob, server.add_alliance(ada, "The Hall", "HALL"))
	server.add_announcement(bob, "One")
	server.skip(60)
	server.add_announcement(ada, "Two")

	assert_eq(_texts(server._alliances.announcements_to_view(ada, "")), ["Two", "One"])


func test_says_what_it_can_not_write() -> void:
	server = FourXFakeServer.new(FourXPackFolder.new("res://tests/content_with_ranks"), clock)
	var ada := server.add_player("Ada")
	server.add_announcement(ada, "One")
	assert_push_error("refuses the announcement of %s: NOT_IN_ALLIANCE." % ada)
	server.add_alliance(ada, "The Hall", "HALL")
	server.add_announcement(ada, " ")
	assert_push_error("INVALID_ANNOUNCEMENT_TEXT")
	server.add_announcement(ada, "a".repeat(501))
	assert_push_error("ANNOUNCEMENT_TOO_LONG")
	server.add_announcement(ada, "One")
	server.add_announcement(ada, "Two")
	assert_push_error("ANNOUNCEMENT_RATE_LIMITED")

	assert_eq(_texts(server._alliances.announcements_to_view(ada, "")), ["One"])


func _texts(view: Dictionary) -> Array:
	var announcements: Array = view.announcements
	return announcements.map(func(entry: Dictionary) -> String: return entry.text)
