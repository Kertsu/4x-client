extends RefCounted
## What something lets a base do more of, such as a second build at the same time: `grants` in the
## pack. Settings, buildings, research, roles, perks and VIP levels can all have them, and they add
## up.
##
## They are kept by the engine's names. The names here are those the client's own rules need.

const JsonRecord := preload("../shared/json_record.gd")

const BUILD_QUEUES := "buildQueues"
const TRAINING_QUEUES := "trainingQueues"
const RESEARCH_QUEUES := "researchQueues"
const MARCHES := "marches"
const MARCH_SIZE := "marchSize"
## The right to take another name. More than one of it is worth nothing.
const RENAME := "rename"

## What a base may do when the pack's settings don't say it.
const DEFAULTS: Dictionary[String, int] = {
	BUILD_QUEUES: 1,
	TRAINING_QUEUES: 1,
	RESEARCH_QUEUES: 1,
}
## The same for settings that have no grants at all.
const DEFAULT_MARCHES := 1


## Those of an entry in the pack. One that a newer engine has and that isn't a number is left out.
static func of(entry: JsonRecord) -> Dictionary[String, int]:
	var grants: Dictionary[String, int] = {}
	var details := entry.record("grants", {})
	for name: String in details.names():
		var amount: Variant = details.raw(name)
		if name in DEFAULTS or amount is float or amount is int:
			grants[name] = details.whole_number(name)
	return grants


## How much all of `sources` give of one of them.
static func total(sources: Array[Dictionary], name: String) -> int:
	var sum := 0
	for grants: Dictionary[String, int] in sources:
		sum += grants.get(name, 0)
	return sum
