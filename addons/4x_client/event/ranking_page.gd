extends "../part/part_state.gd"
## Some places of an event's ranking, as one answer of the server lists them.

const JsonRecord := preload("../shared/json_record.gd")
const RankingPage := preload("ranking_page.gd")

## Others score, and nobody tells. The same goes for the moment at which it is final: that is some
## time after the end of the event, and the server decides when.
const LIFE_MS := 30_000

## The best first, like the server's. Without what the players show, which the answer doesn't have.
var places: Array[FourXRankingEntry] = []
## Where the next page begins, in the server's words. Empty when this is the last one.
var next := ""
## The player's own place, wherever it is. Null for one without points.
var own: FourXRankingEntry
## Whether nothing can change any more.
var is_final := false


static func of(answer: JsonRecord, at_ms: int) -> RankingPage:
	var page := RankingPage.new()
	page.old_from_ms = at_ms + LIFE_MS
	page.next = answer.text("next", "")
	page.is_final = answer.flag("final")
	for entry: JsonRecord in answer.records("entries"):
		page.places.append(FourXRankingEntry.of(entry))
	if answer.has("me"):
		page.own = FourXRankingEntry.of(answer.record("me"))
	return page


## The server tells of a ranking for some weeks. After that there is nothing to see any more, and
## there never will be. Null for any other refusal.
static func of_refusal(code: String, at_ms: int) -> RankingPage:
	if code != "UNKNOWN_EVENT":
		return null

	var page := RankingPage.new()
	page.old_from_ms = at_ms + LIFE_MS
	page.is_final = true
	return page
