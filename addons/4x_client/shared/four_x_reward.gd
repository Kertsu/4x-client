class_name FourXReward
extends RefCounted
## Resources and items that a player can get, or did get. Both are empty when there are none.

const JsonRecord := preload("json_record.gd")

## Amounts by resource id, rounded down like every amount.
var resources: Dictionary[String, int] = {}
## Counts by item id.
var items: Dictionary[String, int] = {}


static func of(entry: JsonRecord) -> FourXReward:
	var reward := FourXReward.new()
	var amounts := entry.numbers("resources", {})
	for resource_id: String in amounts:
		reward.resources[resource_id] = floori(amounts[resource_id])
	reward.items = entry.whole_numbers("items", {})
	return reward


## Another one with the same in it, to change without changing this one.
func copy() -> FourXReward:
	var other := FourXReward.new()
	other.resources = resources.duplicate()
	other.items = items.duplicate()
	return other
