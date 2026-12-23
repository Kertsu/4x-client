extends RefCounted
## Helping each other to build: which upgrades members want help with, asking for it and giving it.
## `help_watch.gd` keeps the list, and what a help changes in the player's own base.

## Somebody on the list isn't among the members that the client knows.
signal found_stranger

const Answer := preload("../connection/answer.gd")
const HelpList := preload("help_list.gd")
const HelpRules := preload("help_rules.gd")
const HelpWatch := preload("help_watch.gd")
const Pack := preload("../pack/pack.gd")
const PartKeeper := preload("../part/part_keeper.gd")

const HELP_PATH := HelpWatch.PATH + "/%s/help"

var _keeper: PartKeeper
var _pack: Pack
var _watch: HelpWatch
## How many orders about help are under way. The list is read again after each of them.
var _orders := 0
## Whether it was said of the last list that a stranger is on it.
var _is_stranger_told := false


func _init(keeper: PartKeeper, pack: Pack, watch: HelpWatch) -> void:
	_keeper = keeper
	_pack = pack
	_watch = watch
	watch.looked.connect(_on_looked)


func is_enabled() -> bool:
	return HelpRules.is_enabled(_pack)


## Whether the server has told. If not, or if that may be old, it is read. Only for a player in an
## alliance: the server refuses it to the others.
func is_known() -> bool:
	return is_enabled() and _watch.list().ask() != null


## All that still run, as far as the client knows. What may be old is read. `alliance` is the
## player's.
func ask(alliance: FourXAlliance) -> Array[FourXHelpRequest]:
	var running: Array[FourXHelpRequest] = []
	if not is_known():
		return running

	var members: Dictionary[String, FourXAllianceMember] = {}
	for member: FourXAllianceMember in alliance.members:
		members[member.base_id] = member
	for request: FourXHelpRequest in _watch.find_list().requests:
		var ends_ms := _end_of(request)
		if ends_ms <= _keeper.now_ms():
			continue
		var member: FourXAllianceMember = members.get(request.base_id)
		if not member and not _is_stranger_told:
			_is_stranger_told = true
			found_stranger.emit()
		# The player's own can end sooner than the list says.
		var place := running.size()
		while place > 0 and running[place - 1].ends_ms > ends_ms:
			place -= 1
		running.insert(place, request.seen_with(ends_ms, member))
	return running


## Seconds until the upgrade ends, by the newest end that the client knows. 0 once it has.
func time_to_help(request: FourXHelpRequest) -> float:
	var list := _watch.find_list()
	var current := list.find(request.id) if list else null
	return _keeper.seconds_until(_end_of(current)) if current else 0.0


## By the server's pack, once it has told.
func most_helps() -> int:
	var list := _watch.find_list()
	return list.most_helps if list else _pack.alliance.most_helps


## What keeps the player from asking for help with `build`, for a player in an alliance.
func missing_for_asking(build: FourXBuild) -> Array[FourXMissing]:
	is_known()
	var list := _watch.find_list()
	var is_asked := list != null and list.find_for(build) != null
	return HelpRules.missing_for_asking(
		_pack, _keeper.find_base(), build, is_asked, _keeper.now_ms()
	)


## The same for helping with `request`. It goes by the newest list and not by what `request` says.
func missing_for_helping(request: FourXHelpRequest) -> Array[FourXMissing]:
	is_known()
	var list := _watch.find_list()
	var current := list.find(request.id) if list else null
	if not current or _end_of(current) <= _keeper.now_ms():
		return [FourXMissing.new("UNKNOWN_BUILD_HELP_REQUEST")]

	return HelpRules.missing_for_helping(
		current.is_own, current.is_helped, current.help_count, list.most_helps
	)


func ask_for(build: FourXBuild) -> Answer:
	var body := {"buildingId": build.building_id, "slot": build.slot, "targetLevel": build.level}
	return await _give_order(HelpWatch.PATH, body)


func help(request: FourXHelpRequest) -> Answer:
	return await _give_order(HELP_PATH % request.id.uri_encode())


## The list is read again before this gives the server's answer, also after a refusal: that means
## that the list was old.
func _give_order(path: String, body: Variant = null) -> Answer:
	_orders += 1
	_watch.follow_orders(true)
	if _keeper.find_base() and is_enabled():
		_watch.list()
	var answer := await _keeper.give_order(path, body)
	_orders -= 1
	_watch.follow_orders(_orders > 0)
	return answer


## The base knows the end of the player's own ones best, such as after a speed-up. One that it
## doesn't have any more has ended.
func _end_of(request: FourXHelpRequest) -> int:
	if not request.is_own:
		return request.ends_ms

	for build: FourXBuild in _keeper.find_base().builds_at(_keeper.now_ms()):
		if request.is_for(build):
			return build.ends_ms
	return _keeper.now_ms()


func _on_looked() -> void:
	_is_stranger_told = false
