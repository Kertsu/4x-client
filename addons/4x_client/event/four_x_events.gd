class_name FourXEvents
extends FourXPart
## The timed events: those that come, those that run, and those that are over but still pay. It is
## [member FourXClient.events].
##
## The server counts the points, and this part never works them out by itself. It reads the events
## again when somebody asks after an order, after the end of a job or after a fight of a march. An
## event begins, ends and goes by the server's clock, at the right moment also without a connection.
## After a sleep, the first answer of the server brings the time up to date. Nothing tells about a
## new event, so while somebody asks, they are also read once a minute.
##
## A reward can be claimed as soon as its tier is reached, and for a while after the event has
## ended. What nobody claimed, the server pays by itself when the event is gone, and files a report
## of the kind [constant FourXReport.EVENT].
##
## An event also has a ranking of the players of one world. That is read only while somebody asks
## for it, and not any more once it is final. It can still be asked for when the event is gone from
## [method all], so keep the [FourXEvent] for that. Only its [member FourXEvent.id] is needed, so
## after a restart of the game a new [FourXEvent] with that id does, too.

const EventList := preload("event_list.gd")
const EventRankings := preload("event_rankings.gd")
const EventStanding := preload("event_standing.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")

var _pack: Pack
var _standing: EventStanding
var _rankings: EventRankings


func _init(
	keeper: PartKeeper, pack: Pack, standing: EventStanding, rankings: EventRankings
) -> void:
	super(keeper)
	_pack = pack
	_standing = standing
	_rankings = rankings
	rankings.changed.connect(changed.emit)


## Every event, the one that begins first at the front. Those of a schedule are here from a day
## before they begin. Empty when there are none. The server's pack counts, so after an update there
## can be one that the game has no words for yet.
func all() -> Array[FourXEvent]:
	var list := _standing.find_list()
	if not list:
		return []

	var base := _keeper.find_base()
	var events := list.events_at(base, _keeper.now_ms())
	for event: FourXEvent in events:
		OrderRules.leave_out_retired(_pack, base, event.missing, _keeper.now_ms())
	return events


## How many rewards can be claimed now, for a badge. It goes down by itself when an event is gone.
func waiting() -> int:
	var list := _standing.find_list()
	return list.waiting_at(_keeper.now_ms()) if list else 0


## Seconds until [param event] begins, ends or is gone, whichever comes next after the state it had
## when you asked for it. 0 when that has happened. It doesn't depend on the phone's clock.
func time_left(event: FourXEvent) -> float:
	return _keeper.seconds_until(event.changes_ms)


## Seconds until the rewards of [param event] can't be claimed any more, also while it still runs or
## is to come. 0 when that is over.
func time_to_claim(event: FourXEvent) -> float:
	return _keeper.seconds_until(event.closes_ms)


## Claims the reward of the tier with this [member FourXEventTier.index], of the event with this
## [member FourXEvent.id]. [member FourXClaim.reward] is what the base got. When the result comes,
## the events and the base are up to date. Only if the connection fails right after the claim ran,
## its result comes half a minute later without that.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]BAD_REQUEST[/code]: the tier is below 0, or this is no id of an event.
## [br]- [code]UNKNOWN_EVENT[/code]: the server has no such event.
## [br]- [code]EVENT_NOT_STARTED[/code]: it is still to come.
## [br]- [code]EVENT_CLOSED[/code]: the time to claim is over. What was reached, the server has
## paid, and the base has it when this result comes.
## [br]- [code]UNKNOWN_TIER[/code]: the event has no such tier.
## [br]- [code]TIER_NOT_REACHED[/code]: it takes more points.
## [br]- [code]ALREADY_CLAIMED[/code]: the reward was claimed before.
func claim(event_id: String, tier: int) -> FourXClaim:
	return await _keeper.claim(
		"%s/%s/claim" % [EventStanding.PATH, event_id.uri_encode()], {"tier": tier}
	)


## The players with the most points in [param event], the best first, of the world that the player's
## base belongs to. Every world has a ranking and a first place of its own. With as many points,
## whoever had them first comes first. A player without points isn't in it. The first 50 come by
## themselves, and the next ones with [method more_places]. Empty until [method is_ranking_known],
## and while nobody has points.
##
## It counts what the server has saved. So a player who was away can be missing for a while, or have
## fewer points than they will have. While somebody asks here, it is read again every half minute,
## also after the end of the event, until [method is_ranking_final]. The names of the players come
## one after the other, ten in a second at most for all rankings together, and can be up to five
## minutes old.
##
## [param event] can be one that isn't in [method all] any more. The server tells of its ranking for
## some weeks. After that this is empty too, unless the client has the final one already.
func ranking(event: FourXEvent) -> Array[FourXRankingEntry]:
	return _rankings.places_of(event.id)


## The player's own place in the ranking of [param event], wherever that is, also when
## [method ranking] doesn't have it yet. Null for a player without points, and until
## [method is_ranking_known]. Asking only for this reads no names of others.
##
## [member FourXEvent.points] can be ahead of it: that counts a job from the moment it ends, and the
## server saves it for the ranking with the player's next order, or before the ranking is final.
func own_place(event: FourXEvent) -> FourXRankingEntry:
	return _rankings.own_place_in(event.id)


## Whether the server has told of the ranking of [param event]. While it is false, an empty
## [method ranking] doesn't mean that nobody has points. Asking this also makes the client read it.
func is_ranking_known(event: FourXEvent) -> bool:
	return _rankings.is_known(event.id)


## Whether nothing in the ranking of [param event] can change any more. That is some time after its
## end, and the server decides when: about a minute, or days when the content pack says so. Until
## then, and until [method is_ranking_known], it is false.
func is_ranking_final(event: FourXEvent) -> bool:
	return _rankings.is_final(event.id)


## Whether there are more places than those in [method ranking]. Show the button for
## [method more_places] while it is true.
func has_more_places(event: FourXEvent) -> bool:
	return _rankings.has_more(event.id)


## Adds the next places to [method ranking] of [param event], up to 50. They are there when the
## result comes. Before [method is_ranking_known], these are the first. When there are no more, it
## is ok and nothing is sent. A second call in the meantime waits for the same ones.
##
## They stay in the list until the player signs out, and are read again with the rest of it, each 50
## with a request of their own. So let the player ask for them, and don't read all of a long
## ranking.
##
## Refusals, besides [constant FourXResult.NO_ANSWER], [constant FourXResult.NOT_SIGNED_IN],
## [constant FourXResult.ANSWER_UNREADABLE], [code]RATE_LIMITED[/code] and
## [code]SERVER_BUSY[/code]. The list stays as it was after these, so call it again:
## [br]- [code]UNKNOWN_EVENT[/code]: the server doesn't tell of this ranking any more.
func more_places(event: FourXEvent) -> FourXResult:
	return await _rankings.read_more(event.id)
