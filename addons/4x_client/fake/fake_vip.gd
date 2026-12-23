extends RefCounted
## The VIP points of a base on the fake server, by the engine's rules.

const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const Pack := preload("../pack/pack.gd")


## The engine's answer about `base`, with the fields this client reads.
static func to_view(pack: Pack, base: FakeBase) -> Dictionary:
	var level := pack.vip.level_at(base.vip_points)
	var view := {
		"level": level,
		"points": base.vip_points,
		"nextLevelPoints": null,
		"bonuses": {"grants": {}},
	}
	if level < pack.vip.last_level():
		view.nextLevelPoints = pack.vip.levels[level + 1].points
	if not pack.vip.levels.is_empty():
		view.bonuses.grants = pack.vip.levels[level].grants
	return view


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
