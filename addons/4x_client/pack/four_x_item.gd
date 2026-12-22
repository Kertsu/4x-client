class_name FourXItem
extends RefCounted
## An item of the content pack: what it does when the base uses one. Using several does it as many
## times.

## It gives [member resources].
const RESOURCES := "resources"
## It ends a running job [member seconds] sooner.
const SPEED_UP := "speedup"

const JsonRecord := preload("../shared/json_record.gd")

const ANY_QUEUE := "any"

var id: String
## [constant RESOURCES], [constant SPEED_UP], or the engine's word for something this version of the
## add-on can't do yet, such as [code]perk[/code]. See [method is_supported].
var effect: String
## What one of them gives, by resource id. The base takes no more than its stores have room for.
## Empty for any other effect.
var resources: Dictionary[String, float] = {}
## How much sooner one of them ends a job. 0 for any other effect.
var seconds: int

## The engine's name for the jobs that a speed-up works on, or `ANY_QUEUE`.
var _queue: String


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	var details := entry.record("effect")
	effect = details.text("type")
	if effect == RESOURCES:
		resources = details.numbers("amounts")
	elif effect == SPEED_UP:
		seconds = details.whole_number("seconds")
		_queue = details.text("queue")


## Whether [method FourXClient.use_item] can use it. The base can have other items too. They can be
## shown, and orders can cost them. A speed-up only for jobs the client doesn't have yet, such as
## healing, counts as supported, but there is no job that it [method works_on].
func is_supported() -> bool:
	return effect in [RESOURCES, SPEED_UP]


## Whether it is a speed-up for the jobs in [param queue]. A job says which one that is:
## [code]item.works_on(build.queue())[/code].
func works_on(queue: String) -> bool:
	return effect == SPEED_UP and _queue in [ANY_QUEUE, queue]
