class_name FourXItem
extends FourXBonus
## An item of the content pack: what it does when the base uses one. Using several does it as many
## times. [member grants], [member modifiers] and [member build_help_bonus_seconds] are what a perk
## gives while it works, and are empty for any other effect. What the item itself does is its
## [member effect]. [member effects] is something else, and the engine has none for perks yet.

## It gives [member resources].
const RESOURCES := "resources"
## It ends a running job [member seconds] sooner.
const SPEED_UP := "speedup"
## It works for [member seconds], and gives what a [FourXBonus] can have while it does.
const PERK := "perk"
## It unlocks [member avatar] or [member frame] for good, see [member FourXClient.profile].
const UNLOCK := "unlock"
## It gives [member vip_points], see [member FourXClient.vip].
const VIP_POINTS := "vipPoints"
## It gives something by chance, and what [method FourXClient.use_item] gives says what it was.
## [member FourXClient.drops] has the chances.
const DROP := "drop"

const ANY_QUEUE := "any"

var id: String:
	get:
		return _id
## [constant RESOURCES], [constant SPEED_UP], [constant PERK], [constant UNLOCK],
## [constant VIP_POINTS], [constant DROP], or the engine's word for something this version of the
## add-on can't do yet. See [method is_supported].
var effect: String:
	get:
		return _effect
## What one of them gives, by resource id. The base takes no more than its stores have room for.
## Empty for any other effect.
var resources: Dictionary[String, float]:
	get:
		return _resources
## How much sooner one of them ends a job, or how long a perk works. 0 for any other effect.
var seconds: int:
	get:
		return _seconds
## Only one perk of a group works at a time. A perk without one in the pack has its own id here, and
## any other effect has none. [method FourXClient.perk_replaced_by] says what that means right now.
var group: String:
	get:
		return _group
## The picture or the frame that it unlocks. One of them is empty, and both are for any other
## effect.
var avatar: String:
	get:
		return _avatar
var frame: String:
	get:
		return _frame
## The VIP points that one of them gives. 0 for any other effect.
var vip_points: int:
	get:
		return _vip_points
## The id of the server's table that it rolls on. Items with the same one have the same chances, see
## [member FourXClient.drops]. Empty for any other effect.
var drop: String:
	get:
		return _drop

var _id: String
var _effect: String
var _resources: Dictionary[String, float]
var _seconds: int
var _group: String
var _avatar: String
var _frame: String
var _vip_points: int
var _drop: String
## The engine's name for the jobs that a speed-up works on, or `ANY_QUEUE`.
var _queue: String


func _init(entry: JsonRecord) -> void:
	_id = entry.text("id")
	var details := entry.record("effect")
	_effect = details.text("type")
	super(details if effect == PERK else JsonRecord.new())

	if effect == RESOURCES:
		_resources = details.numbers("amounts")
		_resources.make_read_only()
	elif effect == SPEED_UP:
		_seconds = details.whole_number("seconds")
		_queue = details.text("queue")
	elif effect == PERK:
		_seconds = details.whole_number("seconds")
		_group = details.text("group", id)
	elif effect == UNLOCK:
		_avatar = details.text("avatar", "")
		_frame = details.text("frame", "")
	elif effect == VIP_POINTS:
		_vip_points = details.whole_number("amount")
	elif effect == DROP:
		_drop = details.text("drop", "")


## Whether [method FourXClient.use_item] can use it. The base can have other items too. They can be
## shown, and orders can cost them.
func is_supported() -> bool:
	return effect in [RESOURCES, SPEED_UP, PERK, UNLOCK, VIP_POINTS, DROP]


## Whether it is a speed-up for the jobs in [param queue]. A job says which one that is:
## [code]item.works_on(build.queue())[/code].
func works_on(queue: String) -> bool:
	return effect == SPEED_UP and _queue in [ANY_QUEUE, queue]
