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

const EventList := preload("event_list.gd")
const KeptAnswer := preload("../part/kept_answer.gd")

const PATH := "events"

var _kept: KeptAnswer


func _init(keeper: PartKeeper) -> void:
	super(keeper)
	keeper.follows_base = true
	_kept = keeper.keep(PATH, EventList.of)


## Every event, the one that begins first at the front. Those of a schedule are here from a day
## before they begin. Empty when there are none. The server's pack counts, so after an update there
## can be one that the game has no words for yet.
func all() -> Array[FourXEvent]:
	var list: EventList = _kept.ask()
	if not list:
		return []

	return list.events_at(_keeper.find_base(), _keeper.now_ms())


## Seconds until [param event] begins, ends or is gone, whichever comes next after the state it had
## when you asked for it. 0 when that has happened. It doesn't depend on the phone's clock.
func time_left(event: FourXEvent) -> float:
	return _keeper.seconds_until(event.changes_ms)
