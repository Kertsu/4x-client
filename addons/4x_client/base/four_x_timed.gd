@abstract class_name FourXTimed
extends RefCounted
## Something about the base that ends at a set moment: a [FourXJob] or a [FourXPerk].
## [method FourXClient.time_left] says how long still.

## When it ends by the server's clock, in Unix milliseconds. The phone's clock may say otherwise. A
## speed-up brings the end of a job forward, and using a perk again puts its end off. Only what you
## ask for after that has the new end.
var ends_ms: int


func _init(timed_ends_ms: int) -> void:
	ends_ms = timed_ends_ms
