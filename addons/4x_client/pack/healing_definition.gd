extends RefCounted
## What the content pack says about healing. It is part of the settings of every base.

const JsonRecord := preload("../shared/json_record.gd")

const DEFAULT_PERCENT := 50.0

## How many percent of what training costs and takes. It can be 0, or more than 100.
var cost_percent: float
var time_percent: float


func _init(settings: JsonRecord) -> void:
	var healing := settings.record("heal", {})
	cost_percent = healing.number("costPercent", DEFAULT_PERCENT)
	time_percent = healing.number("timePercent", DEFAULT_PERCENT)
