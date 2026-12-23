class_name FourXBuildingBonus
extends FourXBonus
## What one building gives at one level. This is about one building: several of one kind add up, all
## but their [member wounded_percent]. All amounts are by resource id, and a resource that isn't in
## there has none.

## More than anybody trains. It is the [member train_capacity] of a level without a limit. A sum
## with it in is even more, so compare with [code]>=[/code].
const UNLIMITED := 1_000_000_000_000

## What it makes in an hour while it runs, whatever its inputs and the stores are like. What the
## whole base makes right now is [method FourXClient.rate_of].
var production_per_hour: Dictionary[String, float]:
	get:
		return _production_per_hour
## What it uses for that in an hour. A building that uses something stands still, and then neither
## makes nor uses anything, while one of these is used up or everything it makes is full.
var consumption_per_hour: Dictionary[String, float]:
	get:
		return _consumption_per_hour
## What it adds to the limits of [method FourXClient.storage_of].
var storage: Dictionary[String, float]:
	get:
		return _storage
## How much of each resource an attacker can't take.
var protected: Dictionary[String, float]:
	get:
		return _protected
## The most units it trains in one order. [constant UNLIMITED] for a level that trains units without
## a limit, which also lifts that of every other building of its kind. 0 for a building that trains
## none. So a bigger number is always better, and [code]count <= train_capacity[/code] is right for
## all of them, also when you add up all buildings of a kind.
var train_capacity: int:
	get:
		return _train_capacity
## How many wounded units it has room for. 0 for a level that takes nobody. What the whole base has
## room for is [method FourXClient.hospital_capacity].
var hospital_capacity: int:
	get:
		return _hospital_capacity
## How many percent of the units that a fight costs the base are wounded and not lost, as long as
## there is room. Of several buildings of one kind only the highest counts, and different kinds add
## up to 100 at most. 0 for a level without a hospital.
var wounded_percent: float:
	get:
		return _wounded_percent

var _production_per_hour: Dictionary[String, float]
var _consumption_per_hour: Dictionary[String, float]
var _storage: Dictionary[String, float]
var _protected: Dictionary[String, float]
var _train_capacity: int
var _hospital_capacity: int
var _wounded_percent: float


## `trains` is whether the pack has a unit that is trained in this building.
func _init(entry: JsonRecord, trains: bool) -> void:
	super(entry)
	_production_per_hour = entry.numbers("productionPerHour", {})
	_consumption_per_hour = entry.numbers("consumptionPerHour", {})
	_storage = entry.numbers("storage", {})
	_protected = entry.numbers("protected", {})
	if trains:
		var has_limit := entry.has("trainCapacity")
		_train_capacity = entry.whole_number("trainCapacity") if has_limit else UNLIMITED
	var hospital := entry.record("hospital", {})
	_hospital_capacity = hospital.whole_number("capacity", 0)
	_wounded_percent = hospital.number("woundedPercent", 0)

	for amounts: Dictionary in [_production_per_hour, _consumption_per_hour, _storage, _protected]:
		amounts.make_read_only()
