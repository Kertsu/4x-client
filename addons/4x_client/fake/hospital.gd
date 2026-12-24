extends RefCounted
## The hospital of a base on the fake server, as the engine's `hospitalFor` and `admitWounded`
## decide it.

const BuildingLevel := preload("../pack/building_level.gd")
const Economy := preload("economy.gd")
const Hospital := preload("hospital.gd")
const Pack := preload("../pack/pack.gd")

const PERCENT := 100.0
## Taking a hundredth of a number drops so many of its digits.
const PERCENT_DIGITS := 2

const CAPACITY_EFFECT := "hospitalCapacity"

## The most wounded it holds.
var capacity := 0
## How many percent of the fallen are only wounded.
var wounded_percent := 0.0


## The rooms of all buildings add up, and `effects`, all that the base has, change the sum once. Of
## several buildings of one kind only the highest percent counts.
static func of(
	pack: Pack, levels: Dictionary[String, PackedInt32Array], effects: Array[FourXEffect]
) -> Hospital:
	var room := 0
	var percent := 0.0
	for building_id: String in pack.buildings:
		var highest := 0.0
		for level: BuildingLevel in Economy.built_of(pack, building_id, levels):
			room += level.gives.hospital_capacity
			highest = maxf(highest, level.gives.wounded_percent)
		percent += highest

	var change := 0.0
	for effect: FourXEffect in effects:
		if effect.type == CAPACITY_EFFECT:
			change += effect.percent

	var hospital := Hospital.new()
	hospital.capacity = percent_of(room, maxf(0.0, PERCENT + change))
	hospital.wounded_percent = minf(PERCENT, percent)
	return hospital


## Who of `losses` finds a place, in the order of their ids. `taken` is how many places are taken
## already, which can be more than there are. The others die.
func admit(losses: Dictionary[String, int], taken: int) -> Dictionary[String, int]:
	var room := maxi(0, capacity - taken)
	var unit_ids := losses.keys()
	unit_ids.sort()

	var admitted: Dictionary[String, int] = {}
	for unit_id: String in unit_ids:
		var count := mini(room, floori(losses[unit_id] * wounded_percent / PERCENT))
		if count > 0:
			admitted[unit_id] = count
			room -= count
	return admitted


## `percent` % of a whole number, rounded down. `percent` isn't below 0. The engine works this out
## exactly, because floats can come out a hair below a whole number and lose a place.
static func percent_of(amount: int, percent: float) -> int:
	# Such as "110.1", or "1.5e-07" for a tiny one.
	var parts := String.num_scientific(percent).split("e")
	var digits := parts[0].replace(".", "")
	var decimals := digits.length() - parts[0].get_slice(".", 0).length()
	if parts.size() > 1:
		decimals -= int(parts[1])

	# Like multiplying on paper, from the last digit on. What is behind the point is dropped.
	var product := 0
	var place := 1
	var to_drop := decimals + PERCENT_DIGITS
	for index: int in range(digits.length() - 1, -1, -1):
		product += int(digits[index]) * amount * place
		if to_drop > 0:
			product /= 10
			to_drop -= 1
		else:
			place *= 10
	for time: int in to_drop:
		product /= 10
	return product
