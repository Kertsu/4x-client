extends RefCounted
## How this screen says things. The add-on has no text for players: it gives numbers and codes, and
## every game finds its own words, icons and languages for them.

const SECONDS_PER_MINUTE := 60
const MINUTES_PER_HOUR := 60


static func resource(client: FourXClient, resource_id: String) -> String:
	var amount := client.amount_of(resource_id)
	var storage := client.storage_of(resource_id)
	var limit := "" if is_inf(storage) else " / %d" % storage
	var full := ", full" if amount >= storage else ""

	return (
		"%s: %d%s, %+d per hour%s" % [resource_id, amount, limit, client.rate_of(resource_id), full]
	)


static func running_jobs(client: FourXClient) -> String:
	var lines: PackedStringArray = []
	for build: FourXBuild in client.builds():
		lines.append(
			"%s to level %d: %s" % [build.building_id, build.level, time(client.time_left(build))]
		)
	for training: FourXTraining in client.trainings():
		lines.append(
			"%d × %s: %s" % [training.count, training.unit_id, time(client.time_left(training))]
		)

	return "nothing" if lines.is_empty() else "\n".join(lines)


static func end_of_session(reason: String) -> String:
	match reason:
		"signed-in-elsewhere", "session-cap":
			return "You went on playing on another phone. Try again to play here."
		"ACCOUNT_BANNED":
			return "You can't play here any more."
		_:
			return "You were signed out: %s" % reason


static func cost(price: FourXCost) -> String:
	var parts: PackedStringArray = []
	for resource_id: String in price.resources:
		parts.append("%d %s" % [price.resources[resource_id], resource_id])
	for item_id: String in price.items:
		parts.append("%d × %s" % [price.items[item_id], item_id])
	parts.append(time(price.seconds))

	return "Costs %s" % ", ".join(parts)


static func missing(entries: Array[FourXMissing]) -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in entries:
		match entry.reason:
			"INSUFFICIENT_RESOURCES", "INSUFFICIENT_ITEMS":
				parts.append("%d more %s" % [entry.needed - entry.available, entry.id])
			"PREREQUISITE_NOT_MET":
				parts.append(_requirement(entry))
			"TRAINING_CAPACITY_EXCEEDED":
				parts.append("at most %d at once" % entry.available)
			"BAD_REQUEST":
				parts.append("1 to %d at once" % entry.available)
			"MAX_LEVEL_REACHED":
				parts.append("nothing above this level")
			"ALREADY_QUEUED":
				parts.append("already being upgraded")
			"QUEUE_BUSY", "TRAINING_BUSY":
				parts.append("a free queue")
			"TRAINING_BUILDING_NOT_BUILT":
				parts.append("a %s" % entry.id)
			_:
				parts.append(entry.reason)

	return "Nothing missing" if parts.is_empty() else "Missing: %s" % ", ".join(parts)


static func time(seconds: float) -> String:
	var whole := ceili(seconds)
	var minutes := whole / SECONDS_PER_MINUTE
	if minutes < MINUTES_PER_HOUR:
		return "%d:%02d" % [minutes, whole % SECONDS_PER_MINUTE]

	return (
		"%d:%02d:%02d"
		% [minutes / MINUTES_PER_HOUR, minutes % MINUTES_PER_HOUR, whole % SECONDS_PER_MINUTE]
	)


static func _requirement(entry: FourXMissing) -> String:
	var options: PackedStringArray = []
	for option: FourXLevelRequirement in entry.any_of:
		options.append("%s level %d" % [option.id, option.level])

	return " or ".join(options)
