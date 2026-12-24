extends RefCounted
## The days in a row that a player claimed the daily reward on the fake server, by the engine's
## rules.

const Fact := preload("fact.gd")
const FakeBase := preload("fake_base.gd")
const FakeStreak := preload("fake_streak.gd")
const FakeVip := preload("fake_vip.gd")
const GameDay := preload("../time/game_day.gd")
const IsoTime := preload("../shared/iso_time.gd")
const Pack := preload("../pack/pack.gd")

var days: int
var claimed_ms: int


func _init(claimed_days: int, last_claimed_ms: int) -> void:
	days = claimed_days
	claimed_ms = last_claimed_ms


## The engine's answer about `base`, with the fields this client reads.
static func to_view(pack: Pack, base: FakeBase, now_ms: int) -> Dictionary:
	if not pack.daily_rewards:
		return {"streak": 0, "claimedToday": false, "nextReward": null}

	var days_so_far := _days_at(pack, base.streak, now_ms)
	return {
		"streak": days_so_far,
		"claimedToday": _is_claimed(pack, base.streak, now_ms),
		"nextReward":
		{
			"reward": _reward_to_view(pack.daily_rewards.after(days_so_far)),
			"vipPoints": pack.daily_rewards.vip_points_after(days_so_far),
		},
	}


## The engine's code for why nothing can be claimed, or an empty text.
static func problem(pack: Pack, base: FakeBase, now_ms: int) -> String:
	if not pack.daily_rewards:
		return "SIGN_IN_DISABLED"

	return "ALREADY_SIGNED_IN" if _is_claimed(pack, base.streak, now_ms) else ""


## Gives `base` today's reward, and the engine's answer about what it got.
static func claim(pack: Pack, base: FakeBase, now_ms: int) -> Dictionary:
	var days_so_far := _days_at(pack, base.streak, now_ms)
	var credited := base.give(pack.daily_rewards.after(days_so_far))
	base.streak = FakeStreak.new(days_so_far + 1, now_ms)
	var vip_points := pack.daily_rewards.vip_points_after(days_so_far)
	FakeVip.award(pack, base, vip_points, now_ms)
	var details := {"streak": base.streak.days}
	base.note(Fact.new("signIn.claimed", now_ms, details))
	base.reports.file(
		"sign-in:%s" % IsoTime.from_unix_ms(now_ms), "signIn.claimed", now_ms, details
	)

	credited["streak"] = base.streak.days
	credited["vipPoints"] = vip_points
	return credited


static func _days_at(pack: Pack, streak: FakeStreak, now_ms: int) -> int:
	if not streak:
		return 0

	var missed_days := _days_since(pack, streak, now_ms) - 1
	return streak.days if missed_days <= pack.daily_rewards.grace_days else 0


static func _is_claimed(pack: Pack, streak: FakeStreak, now_ms: int) -> bool:
	return streak != null and _days_since(pack, streak, now_ms) <= 0


static func _days_since(pack: Pack, streak: FakeStreak, now_ms: int) -> int:
	var hour := pack.day_starts_at_hour
	return GameDay.number(now_ms, hour) - GameDay.number(streak.claimed_ms, hour)


static func _reward_to_view(reward: FourXReward) -> Dictionary:
	return {"resources": reward.resources, "items": reward.items}
