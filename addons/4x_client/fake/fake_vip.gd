extends RefCounted
## The VIP points of a base on the fake server and the daily reward for them, by the engine's rules.

const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const GameDay := preload("../time/game_day.gd")
const IsoTime := preload("../shared/iso_time.gd")
const Pack := preload("../pack/pack.gd")


## The engine's answer about `base`, with the fields this client reads.
static func to_view(pack: Pack, base: FakeBase, now_ms: int) -> Dictionary:
	var level := pack.vip.level_at(base.vip_points)
	var view := {
		"level": level,
		"points": base.vip_points,
		"nextLevelPoints": null,
		"bonuses": {"grants": {}},
		"dailyClaimed": _is_claimed(pack, base, now_ms),
	}
	if level < pack.vip.last_level():
		view.nextLevelPoints = pack.vip.levels[level + 1].points
	if not pack.vip.levels.is_empty():
		view.bonuses.grants = pack.vip.levels[level].gives.grants
	return view


## The engine's code for why no daily reward can be claimed, or an empty text.
static func problem(pack: Pack, base: FakeBase, now_ms: int) -> String:
	if _is_claimed(pack, base, now_ms):
		return "ALREADY_CLAIMED"

	return "" if pack.vip.daily_reward_at(base.vip_level()) else "NO_VIP_DAILY_REWARD"


## Gives `base` today's reward of its level.
static func claim(pack: Pack, base: FakeBase, now_ms: int) -> void:
	var level := base.vip_level()
	var credited := base.give(pack.vip.daily_reward_at(level))
	base.vip_claimed_ms = now_ms

	base.note(Fact.new("vip.dailyClaimed", now_ms, {"level": level}))
	var details := {"level": level, "reward": credited}
	base.reports.file(
		"vip-daily:%s" % IsoTime.from_unix_ms(now_ms), "vip.dailyClaimed", now_ms, details
	)


## Adds points. However many levels that is worth, it is one step up.
static func award(pack: Pack, base: FakeBase, points: int, now_ms: int) -> void:
	if pack.vip.levels.is_empty() or points <= 0:
		return

	var level_before := pack.vip.level_at(base.vip_points)
	base.vip_points += points
	var level := pack.vip.level_at(base.vip_points)
	if level > level_before:
		var details := {"previousLevel": level_before, "level": level, "points": base.vip_points}
		base.note(Fact.new("vip.levelUp", now_ms, details))
		base.reports.file("vip-level:%d" % level, "vip.levelUp", now_ms, details)


static func _is_claimed(pack: Pack, base: FakeBase, now_ms: int) -> bool:
	if pack.vip.levels.is_empty():
		return false

	var hour := pack.day_starts_at_hour
	return GameDay.number(base.vip_claimed_ms, hour) >= GameDay.number(now_ms, hour)
