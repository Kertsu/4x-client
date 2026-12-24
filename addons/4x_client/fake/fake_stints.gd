extends RefCounted
## Since when each base has its rank and its title on the fake server, and what these pay, by the
## engine's rules. A rank and a title run independently, and each starts anew with another one.

const FakeAlliance := preload("fake_alliance.gd")
const IsoTime := preload("../shared/iso_time.gd")
const Pack := preload("../pack/pack.gd")
const Uuid := preload("../shared/uuid.gd")

const MS_PER_SECOND := 1000
const NEVER_MS := 9_223_372_036_854_775_807

## How many payouts the engine lists at a time.
const PAGE_SIZE := 50

## The engine's names for the two kinds of seats.
const RANK := "rank"
const TITLE := "title"

var _pack: Pack
var _stints: Array[Stint] = []


## The time in which a base has one rank or one title.
class Stint:
	extends RefCounted
	var id := Uuid.random()
	var alliance_id: String
	var base_id: String
	## `RANK` or `TITLE`.
	var kind: String
	var role_id: String
	var started_ms: int
	var ended_ms := NEVER_MS
	## Payouts are numbered from 1. All up to this one are claimed.
	var claimed := 0

	func is_for(member_id: String, seat: String, id_of_it: String) -> bool:
		return base_id == member_id and kind == seat and role_id == id_of_it


## What a stint has paid and nobody has claimed: the payouts from `first` to `last`.
class Due:
	extends RefCounted
	var stint: Stint
	var reward: FourXReward
	var interval_ms: int
	var first: int
	var last: int

	func earned_ms(number: int) -> int:
		return stint.started_ms + number * interval_ms


func _init(pack: Pack) -> void:
	_pack = pack


## Ends and starts what has changed in `alliance`. A seat that is the same goes on.
func follow(alliance: FakeAlliance, now_ms: int) -> void:
	var seats := {RANK: alliance.hierarchy.rank_ids, TITLE: alliance.hierarchy.title_ids}
	for stint: Stint in _open_stints(alliance.id):
		var role_ids: Dictionary = seats[stint.kind]
		if role_ids.get(stint.base_id, "") != stint.role_id:
			stint.ended_ms = now_ms

	var open := _open_stints(alliance.id)
	for kind: String in seats:
		var role_ids: Dictionary = seats[kind]
		for base_id: String in role_ids:
			var role_id: String = role_ids[base_id]
			if (
				role_id
				and not open.any(
					func(stint: Stint) -> bool: return stint.is_for(base_id, kind, role_id)
				)
			):
				_start(alliance.id, base_id, kind, role_id, now_ms)


## The engine's answer about what waits for a base.
func to_view(base_id: String, now_ms: int) -> Dictionary:
	var payouts: Array[Dictionary] = []
	for due: Due in _dues(base_id, now_ms):
		# One more than on a page tells whether there is another.
		for number: int in range(due.first, mini(due.last, due.first + PAGE_SIZE) + 1):
			payouts.append(_payout_to_view(due, number))
	payouts.sort_custom(_is_before)

	var page := payouts.slice(0, PAGE_SIZE)
	var next: Variant = null
	if payouts.size() > PAGE_SIZE:
		next = "%s/%s" % [page[-1].earnedAt, page[-1].stintId]
	return {"rewards": page, "next": next}


## Takes everything that waits for a base and gives what it is worth. Null when nothing waits.
func take_all(base_id: String, now_ms: int) -> FourXReward:
	var dues := _dues(base_id, now_ms)
	if dues.is_empty():
		return null

	var total := FourXReward.new()
	for due: Due in dues:
		var count := due.last - due.first + 1
		_add(total.resources, due.reward.resources, count)
		_add(total.items, due.reward.items, count)
		due.stint.claimed = due.last
	return total


func _open_stints(alliance_id: String) -> Array[Stint]:
	return _stints.filter(
		func(stint: Stint) -> bool:
			return stint.alliance_id == alliance_id and stint.ended_ms == NEVER_MS
	)


func _start(
	alliance_id: String, base_id: String, kind: String, role_id: String, now_ms: int
) -> void:
	var stint := Stint.new()
	stint.alliance_id = alliance_id
	stint.base_id = base_id
	stint.kind = kind
	stint.role_id = role_id
	stint.started_ms = now_ms
	_stints.append(stint)


## Of every stint of a base that has paid something which can be claimed at `now_ms`.
func _dues(base_id: String, now_ms: int) -> Array[Due]:
	var dues: Array[Due] = []
	for stint: Stint in _stints:
		if stint.base_id != base_id:
			continue
		var due := _due_of(stint, now_ms)
		if due and due.first <= due.last:
			dues.append(due)
	return dues


## Null when the pack pays nothing for it.
func _due_of(stint: Stint, now_ms: int) -> Due:
	var due := Due.new()
	due.stint = stint
	if stint.kind == RANK:
		var rank: FourXAllianceRank = _pack.alliance.ranks.get(stint.role_id)
		due.reward = rank.reward if rank else null
		due.interval_ms = rank.reward_interval_seconds * MS_PER_SECOND if rank else 0
	else:
		var title: FourXAllianceTitle = _pack.alliance.titles.get(stint.role_id)
		due.reward = title.reward if title else null
		due.interval_ms = title.reward_interval_seconds * MS_PER_SECOND if title else 0
	if not due.reward:
		return null

	@warning_ignore("integer_division")
	due.last = (mini(stint.ended_ms, now_ms) - stint.started_ms) / due.interval_ms
	due.first = stint.claimed + 1
	# What was earned at this moment or before is gone.
	var gone_ms := now_ms - _life_ms()
	if gone_ms >= stint.started_ms:
		@warning_ignore("integer_division")
		var gone := (gone_ms - stint.started_ms) / due.interval_ms
		due.first = maxi(due.first, gone + 1)
	return due


func _life_ms() -> int:
	return _pack.alliance.reward_life_seconds * MS_PER_SECOND


func _payout_to_view(due: Due, number: int) -> Dictionary:
	var earned_ms := due.earned_ms(number)
	return {
		"stintId": due.stint.id,
		"interval": number,
		"kind": due.stint.kind,
		"roleId": due.stint.role_id,
		"earnedAt": IsoTime.from_unix_ms(earned_ms),
		"expiresAt": IsoTime.from_unix_ms(earned_ms + _life_ms()),
		"resources": due.reward.resources,
		"items": due.reward.items,
	}


## Oldest first, and those of one moment by their stint. Moments in this form sort like texts.
func _is_before(left: Dictionary, right: Dictionary) -> bool:
	if left.earnedAt == right.earnedAt:
		return left.stintId < right.stintId
	return left.earnedAt < right.earnedAt


func _add(total: Dictionary[String, int], amounts: Dictionary[String, int], count: int) -> void:
	for id: String in amounts:
		total[id] = total.get(id, 0) + amounts[id] * count
