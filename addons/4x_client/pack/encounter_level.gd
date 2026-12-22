extends RefCounted
## One level of a hostile army: who fights, and what the winner takes home.

const JsonRecord := preload("../shared/json_record.gd")

## Units by their id.
var army: Dictionary[String, int]
var reward := FourXReward.new()


func _init(entry: JsonRecord) -> void:
	army = entry.whole_numbers("army")
	var amounts := entry.numbers("reward", {})
	for resource_id: String in amounts:
		reward.resources[resource_id] = floori(amounts[resource_id])
	reward.items = entry.whole_numbers("items", {})
