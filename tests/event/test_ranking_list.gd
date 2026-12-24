extends GutTest
## A ranking that is put together from pages, while things change between them.

const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const RankingList := preload("res://addons/4x_client/event/ranking_list.gd")
const RankingPage := preload("res://addons/4x_client/event/ranking_page.gd")


func test_a_page_is_what_the_server_said() -> void:
	var page := _page(["ada", "bob"], {"next": "9//bob", "final": true, "me": _entry(7, "cid")})
	assert_eq(_ids_in(page.places), ["ada", "bob"])
	assert_eq([page.places[1].rank, page.places[1].points], [2, 10])
	assert_eq([page.next, page.is_final, page.own.rank], ["9//bob", true, 7])
	assert_null(_page([]).own)


func test_only_an_unknown_event_is_over_for_good() -> void:
	assert_true(RankingPage.of_refusal("UNKNOWN_EVENT", 0).is_final)
	for code: String in ["BAD_REQUEST", "NOT_FOUND", "RATE_LIMITED", "SERVER_BUSY"]:
		assert_null(RankingPage.of_refusal(code, 0), code)


func test_whoever_is_on_two_pages_is_where_the_newer_one_says() -> void:
	var list := _list([_page(["ada", "bob"], {"next": "x"}), _page(["cid", "ada"])])

	assert_eq(_ids_in(list.places), ["bob", "cid", "ada"])
	assert_eq([list.page_count, list.next], [2, ""])


func test_the_newest_page_knows_the_own_place() -> void:
	var before := _page(["ada"], {"next": "x", "me": _entry(9, "cid")})
	var after := _page(["bob"], {"me": _entry(2, "cid")})

	assert_eq(_list([before, after]).own.rank, 2)


## A game shows both.
func test_the_own_place_is_the_same_as_the_one_in_the_list() -> void:
	var before := _page(["ada"], {"next": "x", "me": _entry(1, "ada")})
	var after := _page(["bob"], {"me": _entry(9, "ada")})
	var list := _list([before, after])

	assert_eq([list.own.rank, list.places[0].rank], [1, 1])


## The places on the first page can have changed until it became final.
func test_is_final_only_when_its_first_page_is() -> void:
	var live := _page(["ada"], {"next": "x"})
	var over := _page(["bob"], {"next": "x", "final": true})

	assert_false(_list([live, over]).is_final)
	assert_true(_list([over, over]).is_final)


func test_a_copy_goes_its_own_way() -> void:
	var list := _list([_page(["ada"], {"next": "x", "final": true, "me": _entry(1, "ada")})])
	var copy := list.copy()
	copy.add(_page(["bob"]))

	assert_eq([_ids_in(list.places), list.next, list.page_count], [["ada"], "x", 1])
	assert_eq([_ids_in(copy.places), copy.next, copy.page_count], [["ada", "bob"], "", 2])
	assert_true(copy.is_final)


func _list(pages: Array[RankingPage]) -> RankingList:
	var list := RankingList.new()
	for page: RankingPage in pages:
		list.add(page)
	return list


func _page(ids: Array[String], more: Dictionary = {}) -> RankingPage:
	var entries: Array[Dictionary] = []
	for id: String in ids:
		entries.append(_entry(entries.size() + 1, id))
	var answer := {"entries": entries, "next": null, "me": null, "final": false}
	return RankingPage.of(JsonRecord.of(answer.merged(more, true), "", []), 0)


func _entry(rank: int, id: String) -> Dictionary:
	return {"rank": rank, "id": id, "points": 10}


func _ids_in(places: Array[FourXRankingEntry]) -> Array:
	return places.map(func(place: FourXRankingEntry) -> String: return place.base_id)
