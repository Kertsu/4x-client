class_name FourXPerk
extends FourXTimed
## An item that works for a time, such as a second builder for two days. It isn't a job: nothing
## waits for it, and a speed-up doesn't end it.

## The item that was used. [method FourXClient.find_item] says what it gives.
var item_id: String
## When it was used by the server's clock, in Unix milliseconds. 0 for a perk that was over before
## the server could say anything about it.
var started_ms: int


func _init(used_item_id: String, used_ms: int, perk_ends_ms: int) -> void:
	super(perk_ends_ms)
	item_id = used_item_id
	started_ms = used_ms
