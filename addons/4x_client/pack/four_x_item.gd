class_name FourXItem
extends RefCounted
## An item of the content pack: what it does when the base uses one. Using several does it as many
## times.

## It gives [member resources].
const RESOURCES := "resources"
## It ends a running job [member seconds] sooner.
const SPEED_UP := "speedup"
## It works for [member seconds], and gives [member grants] while it does.
const PERK := "perk"
## It unlocks [member avatar] or [member frame] for good, see [member FourXClient.profile].
const UNLOCK := "unlock"
## It gives [member vip_points], see [member FourXClient.vip].
const VIP_POINTS := "vipPoints"

const Grants := preload("grants.gd")
const JsonRecord := preload("../shared/json_record.gd")

const ANY_QUEUE := "any"

var id: String
## [constant RESOURCES], [constant SPEED_UP], [constant PERK], [constant UNLOCK],
## [constant VIP_POINTS], or the engine's word for something this version of the add-on can't do
## yet, such as [code]drop[/code]. See [method is_supported].
var effect: String
## What one of them gives, by resource id. The base takes no more than its stores have room for.
## Empty for any other effect.
var resources: Dictionary[String, float] = {}
## How much sooner one of them ends a job, or how long a perk works. 0 for any other effect.
var seconds: int
## What a perk lets the base do more of while it works, by the engine's names, such as
## [code]buildQueues[/code]. Empty for a perk that only gives what the add-on doesn't show yet, such
## as strength in fights, and for any other effect.
var grants: Dictionary[String, int] = {}
## Only one perk of a group works at a time. A perk without one in the pack has its own id here, and
## any other effect has none. [method FourXClient.perk_replaced_by] says what that means right now.
var group: String
## The picture or the frame that it unlocks. One of them is empty, and both are for any other
## effect.
var avatar: String
var frame: String
## The VIP points that one of them gives. 0 for any other effect.
var vip_points: int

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
	elif effect == PERK:
		seconds = details.whole_number("seconds")
		grants = Grants.of(details)
		group = details.text("group", id)
	elif effect == UNLOCK:
		avatar = details.text("avatar", "")
		frame = details.text("frame", "")
	elif effect == VIP_POINTS:
		vip_points = details.whole_number("amount")


## Whether [method FourXClient.use_item] can use it. The base can have other items too. They can be
## shown, and orders can cost them. A speed-up only for jobs the client doesn't have yet, such as
## healing, counts as supported, but there is no job that it [method works_on].
func is_supported() -> bool:
	return effect in [RESOURCES, SPEED_UP, PERK, UNLOCK, VIP_POINTS]


## Whether it is a speed-up for the jobs in [param queue]. A job says which one that is:
## [code]item.works_on(build.queue())[/code].
func works_on(queue: String) -> bool:
	return effect == SPEED_UP and _queue in [ANY_QUEUE, queue]
