extends RefCounted
## Something that happened to a base on the fake server, with the engine's names for it. Whatever
## rewards a player for what they do counts facts.

const FactRule := preload("../pack/fact_rule.gd")

## Such as `unit.trained`.
var kind: String
var at_ms: int
## Such as `{"unitId": "guard", "count": 5}`.
var attributes: Dictionary


func _init(of_kind: String, happened_ms: int, details: Dictionary) -> void:
	kind = of_kind
	at_ms = happened_ms
	attributes = details


## What it is worth by `rule`. 0 when the rule isn't about it.
func points_by(rule: FactRule) -> int:
	if rule.on != kind or not _fits(rule.where):
		return 0
	if not rule.per:
		return rule.points

	var counted: float = attributes[rule.per]
	return floori(counted / rule.each) * rule.points


func _fits(where: Dictionary) -> bool:
	return where.keys().all(
		func(name: String) -> bool: return _is_like(attributes[name], where[name])
	)


## `wanted` is a value, a list of values of which one is enough, or a range with a `min`, a `max` or
## both, which are part of it.
func _is_like(value: Variant, wanted: Variant) -> bool:
	if wanted is Array:
		var values: Array = wanted
		return values.any(func(one: Variant) -> bool: return one == value)
	if wanted is Dictionary:
		var limits: Dictionary = wanted
		return value >= limits.get("min", value) and value <= limits.get("max", value)

	return wanted == value
