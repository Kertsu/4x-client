extends RefCounted
## What the server said about one event. It never changes, so what depends on time is worked out for
## the moment you ask about, on the server's clock.
##
## The answer names a state too. That one was true when the server wrote it, so it isn't read here:
## the times say it for every moment.

const BaseState := preload("../base/base_state.gd")
const JsonRecord := preload("../shared/json_record.gd")
const OrderRules := preload("../order/order_rules.gd")
const Requirement := preload("../pack/requirement.gd")

var id: String
var template_id: String

var begins_ms: int
var ends_ms: int
## Rewards can be claimed until then. After that the server pays the rest by itself.
var closes_ms: int

var points: int
var unmet: Array[Requirement]
var tiers: Array[FourXEventTier] = []


func _init(entry: JsonRecord) -> void:
	id = entry.text("eventId")
	template_id = entry.text("templateId")
	begins_ms = entry.moment_ms("startsAt")
	ends_ms = entry.moment_ms("endsAt")
	closes_ms = entry.moment_ms("claimEndsAt")
	points = entry.whole_number("points")
	unmet = Requirement.all_of(entry.records("unmet"))
	for listed: JsonRecord in entry.records("tiers"):
		var tier := FourXEventTier.new()
		tier.index = tiers.size()
		tier.points = listed.whole_number("points")
		tier.reward = FourXReward.of(listed.record("reward"))
		tier.is_reached = listed.flag("reached")
		tier.is_claimed = listed.flag("claimed")
		tier.is_waiting = tier.is_reached and not tier.is_claimed
		tiers.append(tier)


## How many rewards can be claimed before it closes.
func waiting() -> int:
	return tiers.filter(func(tier: FourXEventTier) -> bool: return tier.is_waiting).size()


## Whether the server pays something by itself when it closes. `may_have_scored` is whether the
## player can have more points by now.
func may_pay(may_have_scored: bool) -> bool:
	return tiers.any(
		func(tier: FourXEventTier) -> bool:
			return tier.is_waiting or (may_have_scored and not tier.is_claimed)
	)


## What it is like at `now_ms`, before it closes. A level that `base` has reached since the answer
## isn't missing any more.
func to_event(base: BaseState, now_ms: int) -> FourXEvent:
	var event := FourXEvent.new()
	event.id = id
	event.template_id = template_id
	if now_ms < begins_ms:
		event.state = FourXEvent.UPCOMING
		event.changes_ms = begins_ms
	elif now_ms < ends_ms:
		event.state = FourXEvent.ACTIVE
		event.changes_ms = ends_ms
	else:
		event.state = FourXEvent.ENDED
		event.changes_ms = closes_ms
	event.closes_ms = closes_ms

	event.points = points
	if now_ms < ends_ms:
		event.missing = OrderRules.unmet(base, unmet, now_ms)
	event.tiers = tiers.duplicate()
	return event
