extends RefCounted
## Uses the items of players on the fake server, by the engine's rules.

const Answer := preload("../connection/answer.gd")
const BaseState := preload("../base/base_state.gd")
const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const FakeDrops := preload("fake_drops.gd")
const FakePlayer := preload("fake_player.gd")
const FakeProfiles := preload("fake_profiles.gd")
const FakeVip := preload("fake_vip.gd")
const ItemRules := preload("../item/item_rules.gd")
const Mistakes := preload("mistakes.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")

const MS_PER_SECOND := 1000

const BAD_REQUEST := 400
const NOT_FOUND := 404
const CONFLICT := 409

var _pack: Pack
var _profiles: FakeProfiles
var _drops: FakeDrops


func _init(pack: Pack, profiles: FakeProfiles, drops: FakeDrops) -> void:
	_pack = pack
	_profiles = profiles
	_drops = drops


## Null when `base` has used what `request` says.
func use(
	player: FakePlayer, base: FakeBase, item_id: String, request: Request, now_ms: int
) -> Answer:
	var body: Dictionary = request.body
	var count: int = body.count
	var state := base.to_state()
	var job := _find_target(state, body)
	var item := _pack.items[item_id] if item_id in _pack.items else null
	var is_unlocked := item != null and _profiles.has_all_of(base.id, item)
	var missing := ItemRules.missing(_pack, state, item_id, count, job, now_ms, is_unlocked)
	if not missing.is_empty():
		var reason := missing[0].reason
		var status := BAD_REQUEST if reason in Mistakes.REASONS else CONFLICT
		return _refuse(status, reason, "refused for %s" % item_id)
	if item.effect == FourXItem.DROP and not _drops.has_table_for(item_id):
		push_error("The fake server's pack has no drop table for %s." % item_id)
		return _refuse(NOT_FOUND, "UNKNOWN_DROP", "no drop table for %s" % item_id)

	base.pay({}, {item_id: 1}, count)
	base.credit(item.resources, count)
	if item.effect == FourXItem.SPEED_UP:
		base.speed_up(job.id, item.seconds * count)
	elif item.effect == FourXItem.PERK:
		base.start_perk(item_id, now_ms, now_ms + item.seconds * MS_PER_SECOND)
	elif item.effect == FourXItem.UNLOCK:
		_profiles.unlock(base.id, item)
	elif item.effect == FourXItem.VIP_POINTS:
		FakeVip.award(_pack, base, item.vip_points * count, now_ms)
	elif item.effect == FourXItem.DROP:
		player.open_drop(_drops, base, item_id, count, request.key)
	base.note(Fact.new("item.used", now_ms, {"itemId": item_id, "count": count}))
	return null


## The job an item is for: its queue and its id both have to be right. Null without one.
func _find_target(base: BaseState, body: Dictionary) -> FourXJob:
	if "target" not in body:
		return null

	var target: Dictionary = body.target
	var job_id: String = target.jobId
	var job := base.find_job(job_id)
	return job if job and job.queue() == target.queue else null


func _refuse(status: int, code: String, message: String) -> Answer:
	return Answer.of(status, JSON.stringify({"error": code, "message": message}))
