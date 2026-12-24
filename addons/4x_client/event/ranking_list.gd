extends RefCounted
## The first places of an event's ranking, put together from pages that were read one right after
## the other.
##
## Nobody is in it twice. Somebody can be missing who has scored between two of the reads and moved
## to a page that was read already. They are there with the next list.

const RankingList := preload("ranking_list.gd")
const RankingPage := preload("ranking_page.gd")

## How many pages it has. 0 as long as the server hasn't told of any.
var page_count := 0
## The best first.
var places: Array[FourXRankingEntry] = []
## Where the next page begins, in the server's words. Empty when there is none.
var next := ""
## The player's own place, wherever it is. Null for one without points.
var own: FourXRankingEntry
## Whether nothing can change any more.
var is_final := false


static func beginning_with(page: RankingPage) -> RankingList:
	var list := RankingList.new()
	list.add(page)
	return list


func copy() -> RankingList:
	var same := RankingList.new()
	same.page_count = page_count
	same.places = places.duplicate()
	same.next = next
	same.own = own
	same.is_final = is_final
	return same


## Adds the page that begins at `next`, or the first one. What it says is newer than all from
## before. Only the first one can make the list final, because those after it can be from a later
## moment.
func add(page: RankingPage) -> void:
	if page_count == 0:
		is_final = page.is_final
	var newer_ids := _ids_of(page.places)
	places = places.filter(
		func(place: FourXRankingEntry) -> bool: return place.base_id not in newer_ids
	)
	places.append_array(page.places)
	page_count += 1
	next = page.next
	own = page.own
	for place: FourXRankingEntry in places:
		if own and place.base_id == own.base_id:
			# A game shows both, so they have to say the same.
			own = place


## Everybody in it.
func base_ids() -> Array[String]:
	return _ids_of(places)


func _ids_of(listed: Array[FourXRankingEntry]) -> Array[String]:
	var ids: Array[String] = []
	for place: FourXRankingEntry in listed:
		ids.append(place.base_id)
	return ids
