extends RefCounted
## The announcements of one alliance that the client knows, put together from pages that were read
## at different times.
##
## They have no gap: from the newest one that was read, all are here down to the last. That is what
## `take_newest` keeps up, because new ones push the others into later pages.

const AnnouncementPage := preload("announcement_page.gd")
const AnnouncingRules := preload("announcing_rules.gd")

## Whether the server has told of any page yet.
var is_known := false
## Newest first.
var announcements: Array[FourXAnnouncement] = []
## Where the older ones begin, in the server's words. Empty when it has no more.
var next := ""


## Takes in the first page. What is older stays if the page reaches down to it. Otherwise nobody
## knows what came in between, so the list begins anew.
func take_newest(page: AnnouncementPage) -> void:
	is_known = true
	var older: Array[FourXAnnouncement] = []
	if page.next and _reaches_down_to_known(page):
		var last := page.announcements[-1]
		older = announcements.filter(
			func(known: FourXAnnouncement) -> bool: return _is_newer(last, known)
		)
	# Otherwise the older ones still begin behind the last that was known.
	if older.is_empty():
		next = page.next
	announcements = page.announcements + older
	_drop_forgotten()


## Takes in the page that begins at `cursor`. False when it doesn't fit any more, because the list
## has begun anew in the meantime.
func take_older(page: AnnouncementPage, cursor: String) -> bool:
	if cursor != next:
		return false

	announcements = announcements + page.announcements
	next = page.next
	_drop_forgotten()
	return true


## When the newest was written.
func newest_ms() -> int:
	return AnnouncingRules.NEVER_MS if announcements.is_empty() else announcements[0].posted_ms


## Everybody who wrote one of them, once.
func author_ids() -> Array[String]:
	var ids: Array[String] = []
	for announcement: FourXAnnouncement in announcements:
		if announcement.author_id not in ids:
			ids.append(announcement.author_id)
	return ids


func _reaches_down_to_known(page: AnnouncementPage) -> bool:
	return not announcements.is_empty() and not _is_newer(page.announcements[-1], announcements[0])


## In the engine's order.
func _is_newer(one: FourXAnnouncement, other: FourXAnnouncement) -> bool:
	return (
		one.id > other.id if one.posted_ms == other.posted_ms else one.posted_ms > other.posted_ms
	)


## With so many, the server has nothing older any more.
func _drop_forgotten() -> void:
	if announcements.size() >= AnnouncingRules.MOST_KEPT:
		announcements.resize(AnnouncingRules.MOST_KEPT)
		next = ""
