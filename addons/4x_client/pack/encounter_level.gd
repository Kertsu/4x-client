extends RefCounted
## One level of a hostile army: who fights, and what the winner takes home.

const JsonRecord := preload("../shared/json_record.gd")

## Units by their id.
var army: Dictionary[String, int]
## The promise, rounded down like every amount that a player sees.
var reward := FourXReward.new()
## The resources in it as the pack has them.
var exact_amounts: Dictionary[String, float]
## Whether only a rally can fight it.
var is_rally_only: bool


func _init(entry: JsonRecord) -> void:
	army = entry.whole_numbers("army")
	exact_amounts = entry.numbers("reward", {})
	for resource_id: String in exact_amounts:
		reward.resources[resource_id] = floori(exact_amounts[resource_id])
	reward.items = entry.whole_numbers("items", {})
	is_rally_only = entry.flag("rallyOnly", false)
