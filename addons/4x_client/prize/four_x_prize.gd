class_name FourXPrize
extends RefCounted
## Something the player has won and not collected yet, such as for a place in the ranking of an
## event. It shows how it was when you asked, so ask [method FourXPrizes.all] again for what is true
## now. It is yours: nothing you do to it reaches what the client knows.
##
## What it is called and how it looks is the game's own, by its [member kind] and
## [member details].

## A place in the final ranking of a timed event. [member details] has:
## [br]- [code]eventId[/code] and [code]templateId[/code], like [member FourXEvent.id] and
## [member FourXEvent.template_id].
## [br]- [code]rank[/code]: the player's place, 1 for the best, and their [code]points[/code]. The
## rank is null when only the place of their alliance has won something.
## [br]- [code]allianceId[/code], [code]allianceRank[/code] and [code]alliancePoints[/code]: the
## same for the alliance the player was in at the end of the event. The first two are null when its
## place has won nothing. A prize can be for both places. Then [member reward] has all of it.
## [br]The points of a place that has won nothing can be 0 although there were some, so show only
## those beside a rank.
const EVENT_PLACE := "event.ranked"

const BaseState := preload("../base/base_state.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Prize := preload("four_x_prize.gd")

## For a prize that waits for good.
const NEVER_MS := 9_223_372_036_854_775_807

## The server's id, for [method FourXPrizes.claim].
var id: String
## What it is for, by the engine's name, such as [constant EVENT_PLACE]. A newer engine can have
## kinds that the game has no words for yet. Those can be shown by their [member reward] and claimed
## like any other.
var kind: String
## What the engine wrote about it, by the engine's names. What is in here depends on the
## [member kind]. All numbers in it are floats, and anything can be null.
var details: Dictionary = {}
## What was won. It never changes, whatever happens to the event or the content pack later.
var reward := FourXReward.new()
## What of [member reward] would be lost if the player claimed it now, by resource id, because the
## stores have no room for it. Empty when all of it fits. So warn the player while something is in
## here: they can make room first, and until they claim it, nothing is lost. Items always fit.
##
## It is worked out for this prize alone, from what the base has at this moment. Two prizes that
## both fit may not fit one after the other. The stores go on filling up while a claim is on its
## way, and the server counts with fractions. So a little more can be lost than this says.
var overflow: Dictionary[String, int] = {}
## When it was won, by the server's clock in Unix milliseconds.
var won_ms: int
## The moment it is gone, by the same clock, or [constant NEVER_MS].
## [method FourXPrizes.time_to_claim] says how long that is.
var expires_ms := NEVER_MS


static func of(entry: JsonRecord) -> Prize:
	var prize := Prize.new()
	prize.id = entry.text("id")
	prize.kind = entry.text("kind")
	var written: Variant = entry.raw("details")
	if written is Dictionary:
		prize.details = written
	prize.reward = FourXReward.of(entry.record("reward"))
	var lost := entry.record("preview").numbers("overflow", {})
	for resource_id: String in lost:
		prize._note_overflow(resource_id, lost[resource_id])
	prize.won_ms = entry.moment_ms("createdAt")
	if entry.has("expiresAt"):
		prize.expires_ms = entry.moment_ms("expiresAt")
	return prize


## A copy with what of it `base` has no room for at `now_ms`. Of a resource that the base doesn't
## have yet, only the server knows the limit, so what it said last counts. When it said that after
## `base`, such as right after another claim, `told_ms` is that moment. Then `base` only says how
## much the room has changed since.
func seen_by(base: BaseState, now_ms: int, told_ms: int = NEVER_MS) -> Prize:
	var seen := Prize.new()
	seen.id = id
	seen.kind = kind
	seen.details = details.duplicate(true)
	seen.reward = reward.copy()
	seen.won_ms = won_ms
	seen.expires_ms = expires_ms
	for resource_id: String in reward.resources:
		var lost: float = overflow.get(resource_id, 0)
		if lost > 0.0 and told_ms != NEVER_MS:
			lost += base.room_for(resource_id, told_ms) - base.room_for(resource_id, now_ms)
		elif base.has_resource(resource_id):
			lost = reward.resources[resource_id] - base.room_for(resource_id, now_ms)
		seen._note_overflow(resource_id, lost)
	return seen


func _note_overflow(resource_id: String, lost: float) -> void:
	var promised: int = reward.resources.get(resource_id, 0)
	if lost > 0.0 and promised > 0:
		overflow[resource_id] = mini(ceili(lost), promised)
