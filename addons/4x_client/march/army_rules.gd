extends RefCounted
## What makes an army one that nobody can have, as the engine's `requireValidArmy` decides it.

const Pack := preload("../pack/pack.gd")


## Everything that is wrong with it. The first entry has the code the server would refuse it with.
## An empty army is fine here.
static func missing(pack: Pack, army: Dictionary[String, int]) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	for unit_id: String in unit_ids_of(army):
		if unit_id not in pack.units:
			entries.append(FourXMissing.new("UNKNOWN_UNIT", unit_id))
			continue
		if army[unit_id] < 1:
			entries.append(FourXMissing.new("INVALID_COUNT", unit_id, army[unit_id]))
		if not pack.units[unit_id].can_fight():
			entries.append(FourXMissing.new("UNIT_CANNOT_FIGHT", unit_id))
	return entries


## An order is sent in the order of the alphabet, and the server checks it like that.
static func unit_ids_of(army: Dictionary[String, int]) -> Array[String]:
	var unit_ids := army.keys()
	unit_ids.sort()
	return unit_ids
