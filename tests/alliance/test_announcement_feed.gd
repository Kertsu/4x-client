extends GutTest
## One list out of pages that were read at different times. Every announcement here is a number, and
## a higher one is newer.

const AnnouncementFeed := preload("res://addons/4x_client/alliance/announcement_feed.gd")
const AnnouncementPage := preload("res://addons/4x_client/alliance/announcement_page.gd")

const PAGE_SIZE := 20

var feed: AnnouncementFeed


func before_each() -> void:
	feed = AnnouncementFeed.new()


func test_begins_with_the_first_page() -> void:
	assert_false(feed.is_known)
	feed.take_newest(_page(0, 0))
	assert_true(feed.is_known)
	assert_eq([_known(), feed.next], [[], ""])

	feed.take_newest(_page(30, 1))
	assert_eq([_known(), feed.next], [_down(30, 11), "11"])


func test_goes_on_with_older_ones_to_the_end() -> void:
	feed.take_newest(_page(45, 1))
	assert_true(feed.take_older(_page(25, 1), "26"))
	assert_eq([_known(), feed.next], [_down(45, 6), "6"])
	assert_true(feed.take_older(_page(5, 1), "6"))
	assert_eq([_known(), feed.next], [_down(45, 1), ""])


func test_new_ones_come_on_top_of_all_that_is_known() -> void:
	feed.take_newest(_page(45, 1))
	feed.take_older(_page(25, 1), "26")
	feed.take_newest(_page(48, 1))

	assert_eq([_known(), feed.next], [_down(48, 6), "6"])


func test_the_end_stays_the_end_when_new_ones_come() -> void:
	feed.take_newest(_page(20, 1))
	assert_eq(feed.next, "")
	feed.take_newest(_page(21, 1))

	assert_eq([_known(), feed.next], [_down(21, 1), ""])


func test_a_page_that_just_reaches_down_leaves_no_gap() -> void:
	feed.take_newest(_page(30, 1))
	# Its last one is the newest that is known.
	feed.take_newest(_page(49, 1))

	assert_eq([_known(), feed.next], [_down(49, 11), "11"])


## Nobody can say whether there is something between 50 and 30.
func test_begins_anew_after_a_gap() -> void:
	feed.take_newest(_page(30, 1))
	feed.take_newest(_page(70, 21))

	assert_eq([_known(), feed.next], [_down(70, 51), "51"])


## The server has dropped 1 to 5 when it has 55.
func test_drops_what_the_server_has_forgotten() -> void:
	feed.take_newest(_page(50, 1))
	feed.take_older(_page(30, 1), "31")
	assert_eq(feed.next, "11")
	feed.take_older(_page(10, 1), "11")
	assert_eq([_known(), feed.next], [_down(50, 1), ""])
	feed.take_newest(_page(55, 6))

	assert_eq([_known(), feed.next], [_down(55, 6), ""])


func test_has_no_more_once_it_has_as_many_as_the_server_keeps() -> void:
	feed.take_newest(_page(60, 11))
	feed.take_older(_page(40, 11), "41")
	for newest: int in range(61, 71):
		feed.take_newest(_page(newest, newest - 49))

	assert_eq([_known(), feed.next], [_down(70, 21), ""])


## The one where the older ones begin has gone in the meantime, and all behind it.
func test_an_empty_older_page_is_the_end() -> void:
	feed.take_newest(_page(30, 1))
	assert_true(feed.take_older(_page(0, 0), "11"))

	assert_eq([_known(), feed.next], [_down(30, 11), ""])


func test_an_older_page_for_another_end_does_not_fit() -> void:
	feed.take_newest(_page(30, 1))
	feed.take_newest(_page(70, 21))
	assert_false(feed.take_older(_page(10, 1), "11"))

	assert_eq([_known(), feed.next], [_down(70, 51), "51"])


## The engine sorts those of one moment by their id.
func test_sorts_those_of_one_moment_by_their_id() -> void:
	var page := _page(30, 1)
	for announcement: FourXAnnouncement in page.announcements:
		announcement.posted_ms = 1
	feed.take_newest(page)
	var newer := _page(31, 1)
	for announcement: FourXAnnouncement in newer.announcements:
		announcement.posted_ms = 1
	feed.take_newest(newer)

	assert_eq([_known(), feed.next], [_down(31, 11), "11"])


func test_names_every_author_once() -> void:
	var page := _page(4, 1)
	for index: int in 4:
		page.announcements[index].author_id = ["ada", "bob", "ada", "cleo"][index]
	feed.take_newest(page)

	assert_eq(feed.author_ids(), ["ada", "bob", "cleo"])


## What a server gives that has everything from `newest` down to `oldest`. 0 is for nothing.
func _page(newest: int, oldest: int) -> AnnouncementPage:
	var page := AnnouncementPage.new()
	var last := maxi(oldest, newest - PAGE_SIZE + 1)
	for number: int in _down(newest, last):
		var announcement := FourXAnnouncement.new()
		announcement.id = "%02d" % number
		announcement.posted_ms = number
		page.announcements.append(announcement)
	if last > oldest:
		page.next = str(last)
	return page


func _known() -> Array:
	return feed.announcements.map(
		func(announcement: FourXAnnouncement) -> int: return announcement.id.to_int()
	)


func _down(newest: int, oldest: int) -> Array:
	return range(newest, maxi(oldest, 1) - 1, -1)
