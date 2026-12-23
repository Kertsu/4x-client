class_name FourXMarches
extends FourXPart
## Sends units against the hostile armies on the map, and says how their marches go. It is
## [member FourXClient.marches].
##
## A march walks to its target, fights there, and walks home with what is left of it and the reward.
## Only the server knows how the fight goes, because somebody else may get there first. The client
## reads that when the march arrives.

## A march has reached its target: it fought, or found nobody. [member FourXMarch.outcome] says how
## it went. It comes once for every march, after [signal FourXClient.base_changed], also when the
## march arrived while the phone was asleep or offline. What happened while the game was closed
## isn't told. A march that was called back never arrives.
signal arrived(march: FourXMarch)
## A march is home, with the units that are left of it and what they carry. The base has all of that
## when this comes. It comes like [signal arrived], also for a march that was called back.
signal returned(march: FourXMarch)

const BaseState := preload("../base/base_state.gd")
const MarchRules := preload("march_rules.gd")
const Pack := preload("../pack/pack.gd")
const QueueLimits := preload("../order/queue_limits.gd")

const MS_PER_SECOND := 1000.0

var _pack: Pack


func _init(keeper: PartKeeper, pack: Pack) -> void:
	super(keeper)
	_pack = pack
	keeper.shows_base = true
	# Methods, because a lambda would hold this part. The part holds the keeper and the keeper the
	# lambda, so none of them could ever be freed.
	keeper.march_arrived.connect(_tell_arrived)
	keeper.march_returned.connect(_tell_returned)


## The marches that are out and the last few that came home, oldest first.
func all() -> Array[FourXMarch]:
	var now_ms := _keeper.now_ms()
	var seen: Array[FourXMarch] = []
	for march: FourXMarch in _base().marches():
		seen.append(_with_reward(march, now_ms))
	return seen


## How many may be out at once.
func limit() -> int:
	return QueueLimits.marches(_pack, _base(), _keeper.now_ms())


## The most units that one march may have, all kinds together. 0 without a limit.
func size_limit() -> int:
	return maxi(0, QueueLimits.march_size(_pack, _base(), _keeper.now_ms()))


## How long a march from the base to [param tile] takes, one way. The way home takes as long.
func travel_seconds(tile: Vector2i) -> int:
	var base := _keeper.find_base()
	return MarchRules.travel_seconds(_pack, base.place, tile) if base else 0


## Everything that sending [param army] to a hostile army still needs, so that a screen can show it
## at once. Empty when it can leave. [param spawn_id] is a [member FourXMapSpawn.id], and
## [param army] is units and how many of each, at least 1. The first entry has the reason the
## server would give. An army that is beaten and not back yet is no obstacle: the march then finds
## nobody, unless it is back by the time.
func missing_for_spawn(spawn_id: String, army: Dictionary[String, int]) -> Array[FourXMissing]:
	var base := _keeper.find_base()
	if not base:
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return MarchRules.missing(_pack, base, spawn_id, army, _keeper.now_ms())


## Sends [param army] to a hostile army on the map. The units leave the base at once. What
## buildings and research add to their strength is what the base has now, not what it has when they
## fight.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]UNKNOWN_SPAWN[/code]: the server's pack has no such place.
## [br]- [code]RALLY_REQUIRED[/code]: only a rally can fight the army there.
## [br]- [code]INVALID_COUNT[/code]: nobody is in the army, or fewer than 1 of a unit.
## [br]- [code]UNKNOWN_UNIT[/code]: the server's pack has no such unit.
## [br]- [code]UNIT_CANNOT_FIGHT[/code]: one of the units has no strength in the pack.
## [br]- [code]MARCH_LIMIT_REACHED[/code]: as many marches are out as may be out at once.
## [br]- [code]MARCH_SIZE_EXCEEDED[/code]: more units than one march may have.
## [br]- [code]INSUFFICIENT_UNITS[/code]: the base has fewer at home.
func send_to_spawn(spawn_id: String, army: Dictionary[String, int]) -> FourXResult:
	# A copy, because a game may change its own while the order is still sent.
	var body := {"spawnId": spawn_id, "army": army.duplicate()}
	return await _keeper.give_order_on_base("marches", body)


## Calls a march back that hasn't arrived yet. It turns around at once, and takes as long to come
## home as it has walked. All of its units come home.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]MARCH_NOT_RECALLABLE[/code]: it has arrived, or was called back before.
## [br]- [code]NOT_FOUND[/code]: the server doesn't have the march any more, or not the base.
func recall(march: FourXMarch) -> FourXResult:
	return await _keeper.give_order_on_base("marches/%s/recall" % march.id.uri_encode())


## Seconds until [param march] arrives, after that until it is home, and 0 when it is. It doesn't
## depend on the phone's clock, and knows of a march that was called back after you asked for it.
func time_left(march: FourXMarch) -> float:
	var current := _base().find_march(march.id)
	if not current:
		return 0.0

	var is_out := _keeper.now_ms() < current.arrives_ms
	return _keeper.seconds_until(current.arrives_ms if is_out else current.returns_ms)


## Where [param march] is right now, in tiles, to draw it on the map. The middle of the tile at
## (3, 0) is (3.5, 0.5). A march that is home is in the middle of the base.
func position_of(march: FourXMarch) -> Vector2:
	var home := Rect2(_base().place).get_center()
	var current := _base().find_march(march.id)
	if not current:
		return home

	var now_ms := _keeper.now_ms()
	var target := Vector2(current.tile) + Vector2.ONE / 2.0
	if now_ms < current.arrives_ms:
		var way_ms := float(current.arrives_ms - current.started_ms)
		return home.lerp(target, clampf((now_ms - current.started_ms) / way_ms, 0.0, 1.0))

	# One that was called back has only a part of the way to walk home.
	var whole_way_ms := travel_seconds(current.tile) * MS_PER_SECOND
	return home.lerp(target, clampf((current.returns_ms - now_ms) / whole_way_ms, 0.0, 1.0))


func _tell_arrived(march: FourXMarch) -> void:
	arrived.emit(_with_reward(march, _keeper.now_ms()))


func _tell_returned(march: FourXMarch) -> void:
	returned.emit(_with_reward(march, _keeper.now_ms()))


## The march at `now_ms`, with what it carries home. The base doesn't say that, but the pack does.
func _with_reward(march: FourXMarch, now_ms: int) -> FourXMarch:
	var seen := march.seen_at(now_ms)
	var hostile := _pack.find_army_at(march.spawn_id)
	if march.outcome == FourXMarch.WON and hostile:
		seen.reward = hostile.reward
	return seen


func _base() -> BaseState:
	var base := _keeper.find_base()
	return base if base else BaseState.new()
