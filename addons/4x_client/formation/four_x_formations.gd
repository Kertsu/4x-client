class_name FourXFormations
extends FourXPart
## The formations: line-ups of units that the player saves once, to send them again with one tap and
## to have them guard the base. It is [member FourXClient.formations].
##
## A base has one for every march that it may send at the same time, and they are counted from 0. An
## army is units by their id and how many of each. A formation only says who would go: its units
## belong to it no more than to another one, and it can name more than the base has.

const BaseState := preload("../base/base_state.gd")
const Formation := preload("../base/formation.gd")
const FormationRules := preload("formation_rules.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")

var _pack: Pack


func _init(keeper: PartKeeper, pack: Pack) -> void:
	super(keeper)
	_pack = pack
	keeper.shows_base = true


## The army of every formation, in order. One that the player hasn't saved is empty.
##
## There are as many as [method FourXMarches.limit] says. When a perk ends that let one more march
## leave, the last one is gone from here. The server keeps it until another one is changed with
## [method set_army] or [method set_defending], and it is back with its army when the base may send
## as many marches again. One that comes with a building or a research is here once the client has
## read the base after it.
func all() -> Array[Dictionary]:
	var armies: Array[Dictionary] = []
	for formation: Formation in _usable():
		armies.append(formation.army.duplicate())
	return armies


## The army of one formation, as the player saved it. It can name a unit that the content pack has
## lost since. Empty for one that isn't saved, and for one that isn't in [method all].
func find(slot: int) -> Dictionary[String, int]:
	var usable := _usable()
	if slot < 0 or slot >= usable.size():
		return {}

	return usable[slot].army.duplicate()


## What of a formation could go right now, to give it to [method FourXMarches.send_to_spawn]: at
## most as many of each unit as are at home, and only units that the content pack lets fight. Empty
## when nobody can go.
##
## It can still be more than one march may have, see [method FourXMarches.size_limit]. Whom to leave
## behind is for the player to say, so nobody is left out for that.
## [method FourXMarches.missing_for_spawn] has [code]MARCH_SIZE_EXCEEDED[/code] then.
func units_at_home_for(slot: int) -> Dictionary[String, int]:
	var base := _keeper.find_base()
	if not base:
		return {}

	return FormationRules.at_home(_pack, base, find(slot), _keeper.now_ms())


## Whether a formation guards the base while the player is away. One can guard it with an empty
## army, and then nobody comes. False for one that isn't in [method all].
func is_defending(slot: int) -> bool:
	var usable := _usable()
	return slot >= 0 and slot < usable.size() and usable[slot].defends


## Who would defend the base if it were attacked right now: units by their id and how many of each.
##
## They are the units at home that the formations guarding the base name. Nobody counts twice, so it
## can be fewer than those name together. Units on a march aren't at home. They are again once the
## client has read the base after their return, as in [method FourXClient.units_of]. The wounded
## aren't either.
##
## A unit that the content pack has lost is in it too, as on the server. But the server can't work
## out a fight with it, so tell the player to save the formation without it.
##
## Empty when nobody would. [method is_defending] tells why: either no formation guards the base, or
## those that do have nobody at home.
func garrison() -> Dictionary[String, int]:
	return FormationRules.garrison(_pack, _base(), _keeper.now_ms())


## Everything that stands in the way of saving [param army] as a formation, so that a screen can
## show it at once. Empty when it can be saved. The first entry has the reason the server would
## give. More units than the base has, or than one march may have, are no obstacle.
func missing_for_change(slot: int, army: Dictionary[String, int]) -> Array[FourXMissing]:
	var base := _keeper.find_base()
	if not base:
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return FormationRules.missing(_pack, base, slot, army, _keeper.now_ms())


## Saves [param army] as a formation, in the place of the one that is there. An empty one clears it.
## Leave out what has 0. It is free, and no unit goes anywhere. Whether the formation guards the
## base stays as it is.
##
## While a formation isn't in [method all] any more because a perk has ended, saving another one
## makes the server forget it.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]UNKNOWN_FORMATION[/code]: the base has no such formation now. One that the client
## hasn't read yet is refused like this, too.
## [br]- [code]UNKNOWN_UNIT[/code]: the server's pack has no such unit.
## [br]- [code]INVALID_COUNT[/code]: fewer than 1 of a unit.
## [br]- [code]UNIT_CANNOT_FIGHT[/code]: one of the units has no strength in the pack.
func set_army(slot: int, army: Dictionary[String, int]) -> FourXResult:
	# A copy, because a game may change its own while the order waits.
	var saved := army.duplicate()
	return await _give_order(
		slot, func(known: Formation) -> Formation: return Formation.new(saved, known.defends)
	)


## Lets a formation guard the base, or no longer. Its army stays as it is. It is free, and no unit
## goes anywhere: one that guards the base can still be sent.
##
## Like [method set_army], it makes the server forget a formation that isn't in [method all] any
## more because a perk has ended.
##
## The server takes the whole formation again and checks its army like in [method set_army], with
## the same refusals. So when the content pack has lost one of its units, or one can't fight any
## more, this is refused until the player saves an army without it. [method missing_for_change] says
## so before the order, for the army from [method find].
func set_defending(slot: int, defends: bool) -> FourXResult:
	return await _give_order(
		slot, func(known: Formation) -> Formation: return Formation.new(known.army, defends)
	)


## Gives the order that puts what `change` makes of a formation in its place.
func _give_order(slot: int, change: Callable) -> FourXResult:
	var base := _keeper.find_base()
	if not base:
		return FourXResult.refusal(FourXResult.NOT_SIGNED_IN)
	# The order has to say everything about the formation. What the client has never read, it would
	# overwrite.
	if slot < 0 or slot >= base.formations().size():
		return FourXResult.refusal("UNKNOWN_FORMATION", "the base has no formation %d" % slot)

	var body := _write_order.bind(slot, base.formations()[slot], change)
	return await _keeper.give_order_on_base("formations/%d" % slot, body, Request.PUT)


## The whole formation, as the server takes it. It is written when the order leaves, so what the
## player didn't change is what the server said last, also in its answer to an order that was given
## just before. `earlier` is the formation when the player gave this order, for when the last base
## doesn't have it: the server keeps one that a perk has taken along.
func _write_order(slot: int, earlier: Formation, change: Callable) -> Dictionary:
	var known := _base().formations()
	var ordered: Formation = change.call(known[slot] if slot < known.size() else earlier)
	return {"army": ordered.army, "defends": ordered.defends}


func _usable() -> Array[Formation]:
	return FormationRules.usable(_pack, _base(), _keeper.now_ms())


func _base() -> BaseState:
	var base := _keeper.find_base()
	return base if base else BaseState.new()
