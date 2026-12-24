class_name FourXReport
extends RefCounted
## Something that happened to the base, as the server wrote it down. Only [member is_read]
## changes, and what you hold shows how it was when you asked. It is yours: nothing you do to it
## reaches what the client knows.
##
## How it reads to a player is the game's own to write, by its [member kind]. A march against a
## hostile army has a [FourXMarchReport].

## The player claimed the daily reward. [member payload] has the days in a row as
## [code]streak[/code], and not what the base got.
const DAILY_REWARD := "signIn.claimed"
## The player bought an offer of the store: [code]offerId[/code].
const PURCHASE := "store.purchased"
## A quest started over, and the server paid what was reached and not claimed: [code]questId[/code]
## and [code]steps[/code].
const QUEST := "quest.rewarded"
## A timed event is gone, and the server paid what was reached and not claimed:
## [code]eventId[/code], [code]templateId[/code], the player's [code]points[/code] and the
## [code]tiers[/code], where the first one is 0.
const EVENT := "event.rewarded"
## The player reached a VIP level: [code]level[/code], the [code]previousLevel[/code], and the
## [code]points[/code] they had then. See [signal FourXVip.level_reached].
const VIP_LEVEL := "vip.levelUp"
## The player claimed what their VIP level gives every day: the [code]level[/code] they had then.
## [member reward] is what came in, which [method FourXVip.claim] can't say.
const VIP_DAILY_REWARD := "vip.dailyClaimed"

## The server's id, to find the report again with [method FourXReports.find]. It can be any text, so
## don't take it apart.
var id: String
## What happened, by the engine's name for it, such as [constant PURCHASE]. A newer engine can have
## kinds that the game has no words for yet.
var kind: String
## When it happened, by the server's clock in Unix milliseconds. That can be long before the client
## read it.
var happened_ms: int
## Whether the player has read it, when you asked. See [method FourXReports.mark_read].
var is_read: bool
## The other players in it, as they were at that moment. Empty when there was nobody else.
var players: Array[FourXReportPlayer] = []
## What the base really got. A full store takes less than was promised, and then this has less too,
## down to 0. It is read for a march against a hostile army, [constant PURCHASE], [constant QUEST],
## [constant EVENT] and [constant VIP_DAILY_REWARD]. For any other report it is empty, also when
## [member payload] says that the base got something.
var reward := FourXReward.new()
## Everything the engine wrote about it, by the engine's names. For a kind that this version doesn't
## know, this is where to look. All numbers in it are floats.
var payload: Dictionary = {}


## A copy for the player whose base is [param own_id], without themselves among [member players].
func seen_by(own_id: String) -> FourXReport:
	return _copy_into(FourXReport.new(), own_id)


func _copy_into(seen: FourXReport, own_id: String) -> FourXReport:
	seen.id = id
	seen.kind = kind
	seen.happened_ms = happened_ms
	seen.is_read = is_read
	for player: FourXReportPlayer in players:
		if player.base_id != own_id:
			seen.players.append(player.copy())
	seen.reward.resources = reward.resources.duplicate()
	seen.reward.items = reward.items.duplicate()
	seen.payload = payload.duplicate(true)
	return seen
