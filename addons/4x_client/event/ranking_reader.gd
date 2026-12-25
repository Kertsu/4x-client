extends RefCounted
## The ranking of one event, as a list.
##
## The first page is read again while somebody asks. When a game has wanted more pages, all of them
## are read again with it, one after the other, and the new list takes the place of the old one in
## one step. So a list doesn't get shorter on the way, and its pages are from nearly the same
## moment.

## There is another list. For one with a single page the keeper of the part says so.
signal changed
## The same, for every list and before a game hears of it.
signal replaced
## The pages that were being read are in, or one of them can't be read.
signal _finished(result: FourXResult)

const Answer := preload("../connection/answer.gd")
const BaseState := preload("../base/base_state.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const RankingList := preload("ranking_list.gd")
const RankingPage := preload("ranking_page.gd")

const PATH := "/events/%s/leaderboard?scope=personal&worldId=%s&baseId=%s"
const AFTER := "&after=%s"

var _keeper: PartKeeper
var _path: String
var _first_page: KeptAnswer

## What a game sees.
var _list := RankingList.new()
## The next one, while its pages are being read. Null while none are.
var _coming: RankingList
## How many pages the next one gets, if there are as many.
var _wanted_pages := 1
## Whether a game waits for the pages that are being read.
var _is_awaited := false


## `own_base` is the player's. Every world has a ranking of its own, and this reads the one of the
## world that the base belongs to.
func _init(keeper: PartKeeper, event_id: String, own_base: BaseState) -> void:
	_keeper = keeper
	_path = PATH % [event_id.uri_encode(), own_base.home_world_id, own_base.id]
	_first_page = keeper.keep(_path, RankingPage.of)
	_first_page.to_refused_state = RankingPage.of_refusal
	# With another pack it can be final at another moment, but nothing in it changes.
	_first_page.follows_pack = false
	_first_page.taken.connect(_begin_anew)


## What is known now. When that may be old, it is read again, unless it is final. Pages that are
## being read come in first. Otherwise a player who gives one order after the other would never see
## them.
func ask() -> RankingList:
	if not _list.is_final and not _coming:
		_first_page.ask()
	return _list


## The same, but it reads nothing.
func find_list() -> RankingList:
	return _list


## Reads the page after the last one in the list, or the first. While pages are being read, a
## second call waits for the same ones.
func read_more() -> FourXResult:
	if _list.page_count > 0 and not _list.next:
		return FourXResult.success()

	_wanted_pages = _list.page_count + 1
	_is_awaited = true
	if _coming:
		return await _finished

	_coming = _list.copy()
	return await _read_on()


## Ends every read. A new player needs a new reader.
func stop() -> void:
	_keeper.let_go(_first_page)


func _begin_anew(page: RankingPage) -> void:
	var is_reading := _coming != null
	_coming = RankingList.beginning_with(page)
	if is_reading:
		# It goes on with this one.
		return

	if _has_all_pages():
		_show_coming()
	else:
		@warning_ignore("missing_await")
		_read_on()


## Reads the pages that `_coming` still lacks, and shows it.
func _read_on() -> FourXResult:
	var result := FourXResult.success()
	while result.ok and not _has_all_pages():
		result = await _read_page()

	_is_awaited = false
	if result.ok:
		_show_coming()
	else:
		# The old list stays, and is read again when it is old.
		_coming = null
		_wanted_pages = maxi(1, _list.page_count)
	if result.reason == "UNKNOWN_EVENT":
		_list.next = ""

	# In this order, because a game that hears of the change can ask for the next page right then.
	_finished.emit(result)
	if result.ok:
		changed.emit()
	return result


func _has_all_pages() -> bool:
	return _coming.page_count >= _wanted_pages or (_coming.page_count > 0 and not _coming.next)


func _read_page() -> FourXResult:
	var list := _coming
	var after := AFTER % list.next.uri_encode() if list.next else ""
	var answer := await _keeper.look_up(_path + after, _is_awaited)
	if not answer.is_ok():
		return FourXResult.refusal(answer.code(), answer.message())

	var problems: Array[String] = []
	var page := RankingPage.of(JsonRecord.of(answer.body, "", problems), _keeper.now_ms())
	if not problems.is_empty():
		return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0])

	# When a new first page came in meanwhile, `list` isn't `_coming` any more, and this is in vain.
	list.add(page)
	return FourXResult.success()


func _show_coming() -> void:
	_list = _coming
	_coming = null
	replaced.emit()
