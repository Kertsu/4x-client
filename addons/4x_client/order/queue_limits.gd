extends RefCounted
## How many jobs may run at once, and how many marches may be out.
##
## The server's number is for the moment of its answer. When a perk has ended since, what it granted
## is gone, and the client knows that without asking again.

const BaseState := preload("../base/base_state.gd")
const Grants := preload("../pack/grants.gd")
const Pack := preload("../pack/pack.gd")


static func builds(pack: Pack, base: BaseState, now_ms: int) -> int:
	return base.build_queues - _ended(pack, base, Grants.BUILD_QUEUES, now_ms)


## For every kind of building that trains.
static func trainings(pack: Pack, base: BaseState, now_ms: int) -> int:
	return base.training_queues - _ended(pack, base, Grants.TRAINING_QUEUES, now_ms)


static func researches(pack: Pack, base: BaseState, now_ms: int) -> int:
	return base.research_queues - _ended(pack, base, Grants.RESEARCH_QUEUES, now_ms)


static func marches(pack: Pack, base: BaseState, now_ms: int) -> int:
	return base.march_limit - _ended(pack, base, Grants.MARCHES, now_ms)


## The most units in one march, or `BaseState.NO_LIMIT`. When nothing but a perk has set a limit,
## there is none any more after it.
static func march_size(pack: Pack, base: BaseState, now_ms: int) -> int:
	var ended := _ended(pack, base, Grants.MARCH_SIZE, now_ms)
	if ended == 0:
		return base.march_size

	return base.march_size - ended if base.march_size > ended else BaseState.NO_LIMIT


## What the perks that have ended since the server's answer gave of one grant.
static func _ended(pack: Pack, base: BaseState, grant: String, now_ms: int) -> int:
	var sources: Array[Dictionary] = []
	for perk: FourXPerk in base.perks():
		if perk.ends_ms <= now_ms and perk.item_id in pack.items:
			sources.append(pack.items[perk.item_id].grants)

	return Grants.total(sources, grant)
