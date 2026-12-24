class_name FourXMarches
extends FourXPart
## Sends units against the hostile armies on the map and to the places to gather from, its nodes,
## and says how their marches go. It is [member FourXClient.marches].
##
## A march walks to its target, fights or gathers there, and walks home with what is left of it and
## what it got. Only the server knows how that goes, because somebody else may get there first. The
## client reads it when the march arrives, and again when it leaves its node. Another player can
## also come and drive it off. Nobody tells the client, so it looks every half minute while a march
## gathers, and at once when [member FourXClient.map] shows somebody else at the node.

## A march has reached its target. It fought, or found nobody, and [member FourXMarch.outcome] says
## how it went. Or it has begun to gather, and then the outcome is empty, or
## [constant FourXMarch.GATHERED] when it has left again since. If it had to fight another player's
## march for the node first and won, nothing says so yet, see [member FourXMarch.losses]. If it
## didn't win, the outcome is [constant FourXMarch.LOST] or [constant FourXMarch.DRAW], and it comes
## home without gathering. This signal comes once for every march, after
## [signal FourXClient.base_changed], also when the march arrived while the phone was asleep or
## offline. What happened while the game was closed isn't told. A march that was called back on its
## way never arrives.
signal arrived(march: FourXMarch)
## A march has left its node, with what is in [member FourXMarch.reward]: it is full, the node ran
## dry, it was called back, or another player's march drove it off. That one takes the node only
## when nobody is left here, so then the reward is empty. [member FourXMarch.losses] has everybody
## it lost for the node. It comes like [signal arrived], after that and before [signal returned]. A
## march that found the node empty or taken, or lost the fight for it, didn't gather, so this
## doesn't come.
signal gathered(march: FourXMarch)
## A march is home, with the units that are left of it and what they carry. The base has all of that
## when this comes. It comes like [signal arrived], also for a march that was called back.
signal returned(march: FourXMarch)

const BaseEffects := preload("../order/base_effects.gd")
const BaseState := preload("../base/base_state.gd")
const Gathering := preload("gathering.gd")
const MarchRules := preload("march_rules.gd")
const Pack := preload("../pack/pack.gd")
const QueueLimits := preload("../order/queue_limits.gd")
const VipStanding := preload("../vip/vip_standing.gd")

const MS_PER_SECOND := 1000.0

var _pack: Pack
var _vip: VipStanding
## How the marches in the base gather, by their id. The server doesn't say it. It is fixed when a
## march leaves, so it is worked out as soon as the client hears of one and not again.
var _gatherings: Dictionary[String, Gathering] = {}


func _init(keeper: PartKeeper, pack: Pack, vip: VipStanding) -> void:
	super(keeper)
	_pack = pack
	_vip = vip
	keeper.shows_base = true
	# Methods, because a lambda would hold this part. The part holds the keeper and the keeper the
	# lambda, so none of them could ever be freed.
	keeper.changed.connect(_note_gatherings)
	vip.answered.connect(_note_gatherings)
	keeper.stopped.connect(_forget_gatherings)
	keeper.march_arrived.connect(_tell_arrived)
	keeper.march_gathered.connect(_tell_gathered)
	keeper.march_returned.connect(_tell_returned)


## The marches that are out and the last few that came home, oldest first.
func all() -> Array[FourXMarch]:
	var now_ms := _keeper.now_ms()
	var seen: Array[FourXMarch] = []
	for march: FourXMarch in _base().marches():
		seen.append(_with_pack(march, now_ms))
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


## Everything that sending [param army] to a node still needs, like [method missing_for_spawn].
## [param node_id] is a [member FourXMapNode.id]. A node that is empty or taken is no obstacle, and
## neither is an army that can carry nothing, see [method capacity_of]. But if another player's
## march is there when this one arrives, the two fight, unless the players are allies. So look at
## [member FourXMapNode.occupied_by] first.
func missing_for_node(node_id: String, army: Dictionary[String, int]) -> Array[FourXMissing]:
	var base := _keeper.find_base()
	if not base:
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return MarchRules.missing_for_node(_pack, base, node_id, army, _keeper.now_ms())


## Sends [param army] to a node on the map. It gathers there until it can carry no more or the node
## is empty, and walks home by itself. How much it can carry and how fast it gathers is what the
## base has now, not what it has when they arrive. A march of another player that is there by then
## is attacked, see [method missing_for_node].
##
## The refusals are those of [method send_to_spawn], but [code]UNKNOWN_NODE[/code] when the server's
## pack has no such place, and never [code]RALLY_REQUIRED[/code].
func send_to_node(node_id: String, army: Dictionary[String, int]) -> FourXResult:
	var body := {"nodeId": node_id, "army": army.duplicate()}
	return await _keeper.give_order_on_base("marches", body)


## How much [param army] could carry home from a node if it left now, in whole ones. It can be 0:
## such an army may leave all the same, and turns around at the node with nothing. Until
## [member FourXClient.vip] is known, what the VIP level adds is missing.
func capacity_of(army: Dictionary[String, int]) -> int:
	return floori(Gathering.capacity_of(_pack, army, _effects()))


## About how much [param march] has gathered by now. 0 before the server has said that it gathers.
## Once it has left the node, it is exactly what it took.
##
## The server only says until when a march gathers. The rest follows from the content pack and from
## what makes the units of the base carry more and gather faster. That counts from the moment they
## left, and the client goes by what the base had when it first heard of the march. So this is right
## to the last one for a march that was sent from here. A fight for the node can take some of it, or
## all: then this is too much until the client has heard of the fight, see [signal gathered], and
## less after that. It can also be off when a level or a role that changes this came in before the
## client heard of the march: when another phone sent it, after a restart, or when the first answer
## to the order got lost. It is never more than the full node holds, or than the army could carry
## with what the base had then.
func gathered_by(march: FourXMarch) -> int:
	var known := _base().find_march(march.id)
	var current := known if known else march
	if current.outcome == FourXMarch.GATHERED:
		return current.reward.resources.values().reduce(
			func(sum: int, amount: int) -> int: return sum + amount, 0
		)
	if not known or known.phase != FourXMarch.GATHERING:
		return 0

	var gathering := _find_gathering(known)
	if not gathering:
		return 0
	return gathering.gathered_after(
		_keeper.now_ms() - current.arrives_ms,
		current.leaves_ms - current.arrives_ms,
		_pack.map.nodes[current.node_id].amount
	)


## Calls a march back that is on its way there, or that gathers. One on its way turns around at
## once, and takes as long to come home as it has walked. One that gathers leaves with what it has,
## and has the whole way to walk. All units come home that it hasn't lost in a fight.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]MARCH_NOT_RECALLABLE[/code]: it is on its way home already.
## [br]- [code]NOT_FOUND[/code]: the server doesn't have the march any more, or not the base.
func recall(march: FourXMarch) -> FourXResult:
	return await _keeper.give_order_on_base("marches/%s/recall" % march.id.uri_encode())


## Seconds until [param march] gets to the next thing: until it arrives, while it gathers until it
## leaves its node, and then until it is home. A fight for the node can make it leave sooner. After
## that it is 0, and also while the client waits to hear whether a march could start to gather. It
## doesn't depend on the phone's clock, and knows of a march that was called back after you asked
## for it.
func time_left(march: FourXMarch) -> float:
	var current := _base().find_march(march.id)
	if not current:
		return 0.0

	match current.seen_at(_keeper.now_ms()).phase:
		FourXMarch.OUTBOUND:
			return _keeper.seconds_until(current.arrives_ms)
		FourXMarch.GATHERING:
			return _keeper.seconds_until(current.leaves_ms)
	return _keeper.seconds_until(current.returns_ms)


## Where [param march] is right now, in tiles, to draw it on the map. The middle of the tile at
## (3, 0) is (3.5, 0.5). A march that gathers is in the middle of its node, and one that is home in
## the middle of the base.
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
	if current.seen_at(now_ms).phase in [FourXMarch.OUTBOUND, FourXMarch.GATHERING]:
		return target

	# One that was called back has only a part of the way to walk home.
	var whole_way_ms := travel_seconds(current.tile) * MS_PER_SECOND
	return home.lerp(target, clampf((current.returns_ms - now_ms) / whole_way_ms, 0.0, 1.0))


func _tell_arrived(march: FourXMarch) -> void:
	arrived.emit(_with_pack(march, _keeper.now_ms()))


func _tell_gathered(march: FourXMarch) -> void:
	gathered.emit(_with_pack(march, _keeper.now_ms()))


func _tell_returned(march: FourXMarch) -> void:
	returned.emit(_with_pack(march, _keeper.now_ms()))


## The march at `now_ms`, with what the base doesn't say of it but the pack does: what it won, or
## what there is to gather.
func _with_pack(march: FourXMarch, now_ms: int) -> FourXMarch:
	var seen := march.seen_at(now_ms)
	var hostile := _pack.find_army_at(march.spawn_id)
	if march.outcome == FourXMarch.WON and hostile:
		seen.reward = hostile.reward
	if march.node_id in _pack.map.nodes:
		seen.resource_id = _pack.map.nodes[march.node_id].resource_id
	return seen


## What the base has now that makes its units carry more or gather faster, among all else.
func _effects() -> Array[FourXEffect]:
	return BaseEffects.at(_pack, _base(), _vip.level(), _keeper.now_ms())


func _note_gatherings() -> void:
	for march_id: String in _gatherings.keys():
		if not _base().find_march(march_id):
			_gatherings.erase(march_id)
	for march: FourXMarch in _base().marches():
		_find_gathering(march)


func _forget_gatherings() -> void:
	_gatherings.clear()


## Null for a march that has left its node or goes to none that the pack has.
func _find_gathering(march: FourXMarch) -> Gathering:
	if march.id in _gatherings:
		return _gatherings[march.id]
	if march.outcome or march.node_id not in _pack.map.nodes:
		return null

	var node := _pack.map.nodes[march.node_id]
	var gathering := Gathering.of(_pack, node, march.army, _effects())
	# Until the VIP level is in, something can be missing. Its answer leads here again.
	if _vip.is_up_to_date():
		_gatherings[march.id] = gathering
	return gathering


func _base() -> BaseState:
	var base := _keeper.find_base()
	return base if base else BaseState.new()
