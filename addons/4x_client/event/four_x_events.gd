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

const EventList := preload("event_list.gd")
const EventStanding := preload("event_standing.gd")

var _standing: EventStanding


func _init(keeper: PartKeeper, standing: EventStanding) -> void:
	super(keeper)
	_standing = standing


## Every event, the one that begins first at the front. Those of a schedule are here from a day
## before they begin. Empty when there are none. The server's pack counts, so after an update there
## can be one that the game has no words for yet.
func all() -> Array[FourXEvent]:
	var list := _standing.find_list()
	if not list:
		return []

	return list.events_at(_keeper.find_base(), _keeper.now_ms())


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
