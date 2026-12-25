extends "../part/part_state.gd"
## Some announcements of an alliance, as one answer of the server lists them.

const AnnouncementPage := preload("announcement_page.gd")
const AnnouncingRules := preload("announcing_rules.gd")
const JsonRecord := preload("../shared/json_record.gd")

## Others write, and not everybody is told.
const LIFE_MS := 10_000

## Without what the authors show, which the answer doesn't have. Newest first, like the server's.
var announcements: Array[FourXAnnouncement] = []
## Where the older ones begin, in the server's words. Empty when there are none.
var next := ""
## Whose they are. Empty when there are none.
var alliance_id := ""


static func of(answer: JsonRecord, at_ms: int) -> AnnouncementPage:
	var page := AnnouncementPage.new()
	page.next = answer.text("next", "")
	for entry: JsonRecord in answer.records("announcements"):
		page.announcements.append(FourXAnnouncement.of(entry))
		page.alliance_id = entry.text("allianceId")

	page.old_from_ms = at_ms + LIFE_MS
	if not page.announcements.is_empty():
		# Until then nobody can write another one.
		var next_post_ms := page.announcements[0].posted_ms + AnnouncingRules.INTERVAL_MS
		page.old_from_ms = maxi(page.old_from_ms, next_post_ms)
	return page
