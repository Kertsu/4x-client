@abstract class_name FourXJob
extends FourXTimed
## Something the base is busy with until a set moment. [method FourXClient.time_left] says how long
## still.

## The server's id. Empty for a job that was over before the server could say anything about it.
var id: String


func _init(job_id: String, job_ends_ms: int) -> void:
	super(job_ends_ms)
	id = job_id


## The engine's name for jobs of this kind: [code]build[/code], [code]training[/code],
## [code]heal[/code] or [code]research[/code]. A game can hand it on to
## [method FourXItem.works_on] without looking at it.
@abstract func queue() -> String

## Whether [param other] does the same, such as work on the same building.
@abstract func is_like(other: FourXJob) -> bool
