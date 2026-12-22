class_name FourXCost
extends RefCounted
## What an order costs.

## Amounts by resource id, in whole numbers.
var resources: Dictionary[String, int] = {}
var items: Dictionary[String, int] = {}
## How long the job takes.
var seconds: int


func _init(
	resource_cost: Dictionary[String, float],
	item_cost: Dictionary[String, int],
	seconds_each: int,
	count: int = 1
) -> void:
	for resource_id: String in resource_cost:
		resources[resource_id] = ceili(resource_cost[resource_id] * count)
	for item_id: String in item_cost:
		items[item_id] = item_cost[item_id] * count
	seconds = seconds_each * count
