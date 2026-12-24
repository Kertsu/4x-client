extends RefCounted
## The rankings of the events that somebody has asked about. Each is read only while somebody asks,
## and not any more once it is final.

## There is another list to show.
signal changed

const Clock := preload("../time/clock.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const ProfileReader := preload("../profile/profile_reader.gd")
const RankingList := preload("ranking_list.gd")
const RankingReader := preload("ranking_reader.gd")

## For how long after the last question a ranking still counts as one that somebody looks at.
const LOOKED_AT_MS := 1000

var _keeper: PartKeeper
var _clock: Clock
## By the id of the event.
var _readers: Dictionary[String, RankingReader] = {}
## When a game last asked for the places of each, in ticks.
var _asked_ms: Dictionary[String, int] = {}
## Of everybody in them but the player. It is one for all, because each reads ten in a second, and
## the engine lets a player read twenty.
var _profiles: ProfileReader
## What the player shows. It isn't in the readers, because it can change while they look, and a
## screen can want only that.
var _own_profile: ProfileReader


## `keeper` is for the rankings alone. What the player does makes them old.
func _init(keeper: PartKeeper, clock: Clock) -> void:
	_keeper = keeper
	_clock = clock
	_profiles = ProfileReader.new(keeper, clock)
	_own_profile = ProfileReader.new(keeper, clock)
	keeper.follows_base = true
	keeper.changed.connect(changed.emit)
	keeper.stopped.connect(_forget)


## Whether the server has told of this one.
func is_known(event_id: String) -> bool:
	return _ask(event_id).page_count > 0


func is_final(event_id: String) -> bool:
	return _ask(event_id).is_final


## Whether there are more places than those in `places_of`.
func has_more(event_id: String) -> bool:
	return _ask(event_id).next != ""


## The places that are known, the best first. Whose profile isn't known yet has no name.
func places_of(event_id: String) -> Array[FourXRankingEntry]:
	var seen: Array[FourXRankingEntry] = []
	var reader := _find_reader(event_id)
	if not reader:
		return seen

	var own_id := _keeper.find_base().id
	var list := reader.ask()
	_asked_ms[event_id] = _clock.ticks_ms()
	_profiles.ask(_ids_looked_at(own_id))
	for place: FourXRankingEntry in list.places:
		if place.base_id == own_id:
			seen.append(_seen_own(place))
		else:
			seen.append(place.seen_by(own_id, _profiles.find(place.base_id)))
	return seen


## Null for a player without points. This reads nobody else's profile.
func own_place_in(event_id: String) -> FourXRankingEntry:
	var own := _ask(event_id).own
	return _seen_own(own) if own else null


func read_more(event_id: String) -> FourXResult:
	var reader := _find_reader(event_id)
	if not reader:
		return FourXResult.refusal(FourXResult.NOT_SIGNED_IN)

	return await reader.read_more()


## Says that the player may show something else now.
func outdate_own_profile() -> void:
	_own_profile.outdate()


func _ask(event_id: String) -> RankingList:
	var reader := _find_reader(event_id)
	return reader.ask() if reader else RankingList.new()


## Null while nobody is signed in.
func _find_reader(event_id: String) -> RankingReader:
	var base := _keeper.find_base()
	if not base:
		return null

	if event_id not in _readers:
		var reader := RankingReader.new(_keeper, event_id, base.id)
		reader.replaced.connect(_drop_profiles)
		reader.changed.connect(changed.emit)
		_readers[event_id] = reader
	return _readers[event_id]


## Everybody but the player in the rankings that somebody looks at, once.
func _ids_looked_at(own_id: String) -> Array[String]:
	var ids: Dictionary[String, bool] = {}
	for event_id: String in _asked_ms:
		if _clock.ticks_ms() - _asked_ms[event_id] <= LOOKED_AT_MS:
			for base_id: String in _readers[event_id].find_list().base_ids():
				ids[base_id] = true
	ids.erase(own_id)
	return ids.keys()


## Forgets whoever isn't in any ranking any more.
func _drop_profiles() -> void:
	var ids: Array[String] = []
	for reader: RankingReader in _readers.values():
		ids.append_array(reader.find_list().base_ids())
	_profiles.keep_only(ids)


func _seen_own(place: FourXRankingEntry) -> FourXRankingEntry:
	_own_profile.ask([place.base_id])
	return place.seen_by(place.base_id, _own_profile.find(place.base_id))


func _forget() -> void:
	for reader: RankingReader in _readers.values():
		reader.stop()
	_readers.clear()
	_asked_ms.clear()
	_profiles.forget()
	_own_profile.forget()
