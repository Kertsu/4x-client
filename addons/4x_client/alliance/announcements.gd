extends RefCounted
## What members have written to everybody in the player's alliance.
##
## The first page is read again while somebody asks, and an older one only when a game wants it.
## `announcement_feed.gd` makes one list of them. The server's answers name only the base of an
## author. Members show the rest in the alliance itself, and for everybody else the profile is read.

## There are older announcements to show, or none any more.
signal changed
## The server says that the player isn't in this alliance any more.
signal found_elsewhere

const AnnouncementFeed := preload("announcement_feed.gd")
const AnnouncementPage := preload("announcement_page.gd")
const Answer := preload("../connection/answer.gd")
const Clock := preload("../time/clock.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const ProfileReader := preload("../profile/profile_reader.gd")

const PATH := "alliance/announcements"
const WHOLE_PATH := "/bases/%s/" + PATH
const AFTER := "?after=%s"

var _keeper: PartKeeper

## The first page. Null until somebody asks for it, so that a game without announcements reads
## nothing.
var _newest: KeptAnswer
## A new one for every alliance, so that a late answer about the last one finds its own.
var _feed := AnnouncementFeed.new()
## The alliance that `_feed` is about.
var _alliance_id := ""
## Of the authors who aren't in the alliance any more.
var _profiles: ProfileReader
## The older page that is being read, or null.
var _older: OlderRead
## How many are being written. The first page is read again after each of them.
var _writes := 0


## A read that everybody waits for who wants older ones in the meantime.
class OlderRead:
	extends RefCounted
	signal finished(result: FourXResult)


func _init(keeper: PartKeeper, clock: Clock) -> void:
	_keeper = keeper
	_profiles = ProfileReader.new(keeper, clock)
	keeper.stopped.connect(forget)


## Whether the server has told of any for the player's alliance. If not, or if that may be old, it
## is read. The server refuses it to a player in none.
func is_known(alliance: FourXAlliance) -> bool:
	_open(alliance)
	_newest.ask()
	return _feed.is_known


## All that are known, newest first. An author whose profile isn't known yet has no name.
func ask(alliance: FourXAlliance) -> Array[FourXAnnouncement]:
	is_known(alliance)
	var members: Dictionary[String, FourXAllianceMember] = {}
	for member: FourXAllianceMember in alliance.members:
		members[member.base_id] = member
	_profiles.ask(
		_feed.author_ids().filter(func(base_id: String) -> bool: return base_id not in members)
	)

	var own_id := _keeper.find_base().id
	var seen: Array[FourXAnnouncement] = []
	for each: FourXAnnouncement in _feed.announcements:
		var member: FourXAllianceMember = members.get(each.author_id)
		var profile := _profiles.find(each.author_id)
		if member:
			seen.append(each.seen_by(own_id, member.name, member.avatar, member.frame))
		elif profile:
			seen.append(each.seen_by(own_id, profile.name, profile.avatar, profile.frame))
		else:
			seen.append(each.seen_by(own_id, "", "", ""))
	return seen


## Whether the server has older ones than those that are known.
func has_older(alliance: FourXAlliance) -> bool:
	return is_known(alliance) and _feed.next != ""


## When the newest that is known was written.
func newest_ms(alliance: FourXAlliance) -> int:
	is_known(alliance)
	return _feed.newest_ms()


## Writes to everybody. The new one is on the first page when this gives the server's answer, for a
## player who is in `alliance`. It is null for one who is in none, as far as the client knows.
func write(alliance: FourXAlliance, text: String) -> Answer:
	_writes += 1
	if alliance:
		_open(alliance)
		_newest.follows_orders = true
	var answer := await _keeper.give_order(PATH, {"text": text})
	_writes -= 1
	if _newest:
		_newest.follows_orders = _writes > 0
	return answer


## Reads the page after the last that is known, or the first one. While it does, a second call
## waits for the same page.
func read_older(alliance: FourXAlliance) -> FourXResult:
	_open(alliance)
	if _older:
		return await _older.finished

	var read := OlderRead.new()
	_older = read
	var result := await _read_older()
	if _older == read:
		_older = null
	read.finished.emit(result)
	return result


## Says that there may be a newer one.
func outdate() -> void:
	if _newest:
		_newest.outdate()


## Forgets everything, because the player is in another alliance, in none, or gone.
func forget() -> void:
	if _newest:
		_keeper.let_go(_newest)
	_newest = null
	_feed = AnnouncementFeed.new()
	_older = null
	_profiles.forget()


## Begins to keep the first page. No order changes it but `write`.
func _open(alliance: FourXAlliance) -> void:
	_alliance_id = alliance.id
	if _newest:
		return

	_newest = _keeper.keep(PATH, AnnouncementPage.of)
	_newest.follows_pack = false
	_newest.follows_orders = _writes > 0
	_newest.taken.connect(_take_newest)
	_newest.reader.answered.connect(_on_answered)


func _read_older() -> FourXResult:
	var feed := _feed
	while not feed.is_known or feed.next:
		var cursor := feed.next
		var path := WHOLE_PATH % _keeper.find_base().id
		var after := AFTER % cursor.uri_encode() if cursor else ""
		var answer := await _keeper.look_up(path + after)
		if not answer.is_ok():
			if feed == _feed:
				_on_answered(answer)
			return FourXResult.refusal(answer.code(), answer.message())

		var problems: Array[String] = []
		var page := AnnouncementPage.of(JsonRecord.of(answer.body, "", problems), _keeper.now_ms())
		if not problems.is_empty():
			return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0])

		if not cursor:
			_take_newest(page)
		elif _is_ours(page) and not feed.take_older(page, cursor):
			continue
		if feed == _feed:
			changed.emit()
		break

	return FourXResult.success() if feed == _feed else FourXResult.refusal("NOT_IN_ALLIANCE")


func _take_newest(page: AnnouncementPage) -> void:
	if _is_ours(page):
		_feed.take_newest(page)
		_profiles.keep_only(_feed.author_ids())


## The player can be in another alliance by now, before the client has heard of it.
func _is_ours(page: AnnouncementPage) -> bool:
	if page.alliance_id in ["", _alliance_id]:
		return true

	_lose_alliance()
	return false


func _on_answered(answer: Answer) -> void:
	if answer.is_final() and answer.code() == "NOT_IN_ALLIANCE":
		_lose_alliance()


## Nobody may see any of it now, also before the alliance itself is read again.
func _lose_alliance() -> void:
	var was_known := _feed.is_known
	_feed = AnnouncementFeed.new()
	found_elsewhere.emit()
	if was_known:
		changed.emit()
