extends RefCounted
## Keeps the list of upgrades that members want help with, and looks at it by itself while one of
## the player's own is on it.
##
## A help lets the player's upgrade end sooner, and nobody tells the phone. The base says nothing
## about help, so the list is what shows it: it is short, and has the end of every upgrade. When
## that is another one than in the base, the base is read again. Once as many have helped as may, or
## the upgrade has ended, nothing is looked at any more.

## The server says that the player is in no alliance.
signal found_nobody_in
## The server has told something new about the list, or refused it.
signal looked

const Answer := preload("../connection/answer.gd")
const Clock := preload("../time/clock.gd")
const HelpList := preload("help_list.gd")
const HelpRules := preload("help_rules.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Pack := preload("../pack/pack.gd")
const PartKeeper := preload("../part/part_keeper.gd")

const PATH := "alliance/build-help"

const MS_PER_SECOND := 1000.0

## From one look to the next. An upgrade takes hours, and a help some minutes off that. It is as
## often as for a march that gathers.
const LOOK_AFTER_MS := 30_000

## No look is needed.
const NEVER_MS := -1

var _keeper: PartKeeper
var _pack: Pack
var _clock: Clock

## Null until somebody needs it, so that a game without build help reads nothing.
var _kept: KeptAnswer
## Whether the client knows which upgrades of the player wait for help. After signing in it doesn't:
## they can have asked before the game was closed.
var _is_sure := false
## The list before the one that comes in.
var _last: HelpList
## When the server last answered, in ticks.
var _looked_ms := 0
## Whether the orders that are under way change the list.
var _follows_orders := false
## Whether the player gave an order about help since the client last knew them to be in no alliance.
## It can have been for one that the client doesn't know of yet.
var _may_have_asked := false
## Whether the base is read anyway, after an order of the player's.
var _is_base_coming := false
## For the next look.
var _alarm: Clock.Alarm


func _init(keeper: PartKeeper, pack: Pack, clock: Clock) -> void:
	_keeper = keeper
	_pack = pack
	_clock = clock
	keeper.ordered.connect(_on_ordered)
	keeper.base_changed.connect(_on_base_changed)
	keeper.stopped.connect(_forget_player)
	pack.replaced.connect(_on_pack_replaced)


## The list, to ask for it and to read it with an order. Only for a signed in player.
func list() -> KeptAnswer:
	if not _kept:
		_kept = _keeper.keep(PATH, _to_list)
		_kept.follows_orders = _follows_orders
		_kept.reader.answered.connect(_on_answered)
	return _kept


## Whether the list is read again after the next order. None changes it but those about help.
func follow_orders(are_about_help: bool) -> void:
	_follows_orders = are_about_help
	_may_have_asked = _may_have_asked or are_about_help
	if _kept:
		_kept.follows_orders = are_about_help


## What the server said last, or null. This reads nothing.
func find_list() -> HelpList:
	return _kept.find_state() if _kept else null


## Forgets the list, because the player is in another alliance or in none. What they asked for in
## the last one is gone with that, but somebody can have helped before. In a new one, they can have
## asked before the client knew that they are in it.
func forget(is_in_one: bool) -> void:
	if _keeper.find_base() and not _is_base_coming and _is_base_old(null):
		_keeper.read_base_again()
	if _kept:
		_keeper.let_go(_kept)
	_kept = null
	_last = null
	_is_sure = not (is_in_one and _may_have_asked)
	if not is_in_one:
		_may_have_asked = _follows_orders
	_plan()


func _forget_player() -> void:
	forget(false)
	_is_sure = false


func _on_ordered() -> void:
	_is_base_coming = true


func _on_base_changed() -> void:
	_is_base_coming = false
	_plan()


## The list is gone with the pack that it was read under. So it is looked at once more, if there was
## one. The base comes in with the pack, and that sets the alarm.
func _on_pack_replaced() -> void:
	_is_sure = _is_sure and not _last


func _to_list(answer: JsonRecord, at_ms: int) -> HelpList:
	return HelpList.of(answer, at_ms, _keeper.find_base().id)


## Sets the alarm for the next look, or none.
func _plan() -> void:
	if _alarm:
		_alarm.cancel()
	_alarm = null
	var wait_ms := _ms_until_look()
	if wait_ms != NEVER_MS:
		_alarm = _clock.alarm_in(wait_ms / MS_PER_SECOND)
		_alarm.rang.connect(_look)


func _ms_until_look() -> int:
	var base := _keeper.find_base()
	if not base or not HelpRules.is_enabled(_pack):
		return NEVER_MS
	var builds := base.builds_at(_keeper.now_ms())
	if builds.is_empty():
		# One that starts from now on hasn't been asked for.
		_is_sure = true
	if not _is_sure:
		return 0

	var known := find_list()
	for build: FourXBuild in builds:
		var request := known.find_for(build) if known else null
		if request and known.has_room(request):
			return maxi(0, _looked_ms + LOOK_AFTER_MS - _clock.ticks_ms())
	return NEVER_MS


func _look() -> void:
	_alarm = null
	# The answer that is on its way plans the next look.
	if _kept and _kept.reader.is_reading():
		return
	# Since the alarm was set, the upgrade can have ended, and somebody can have asked.
	if _ms_until_look() == 0:
		list().read_again()
	else:
		_plan()


func _on_answered(answer: Answer) -> void:
	# Whoever heard of the list before this can have signed the player out by now.
	if not answer.is_final() or not _keeper.find_base():
		return

	_looked_ms = _clock.ticks_ms()
	_is_sure = true
	if answer.code() == "NOT_IN_ALLIANCE":
		forget(false)
		found_nobody_in.emit()
	else:
		if answer.is_ok():
			if _is_base_old(find_list()):
				_keeper.read_base_again()
			_last = find_list()
		_plan()
	looked.emit()


## Whether `newer` has another end for an upgrade of the player than the base. One that was on the
## last list and isn't on this one has ended. `newer` is null for no list.
func _is_base_old(newer: HelpList) -> bool:
	for build: FourXBuild in _keeper.find_base().builds_at(_keeper.now_ms()):
		var request := newer.find_for(build) if newer else null
		if request and request.ends_ms != build.ends_ms:
			return true
		if not request and _last and _last.find_for(build):
			return true
	return false
