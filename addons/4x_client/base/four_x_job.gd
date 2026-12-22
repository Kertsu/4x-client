@abstract class_name FourXJob
extends RefCounted
## Something the base is busy with until a set moment. [method FourXClient.time_left] says how long
## still.

## The server's id. Empty for a job that was over before the server could say anything about it.
var id: String

## When it ends by the server's clock, in Unix milliseconds. The phone's clock may say otherwise. A
## speed-up brings the end forward, and only a job that you ask for after it has the new one.
var ends_ms: int


func _init(job_id: String, job_ends_ms: int) -> void:
	id = job_id
	ends_ms = job_ends_ms


## The engine's name for jobs of this kind: [code]build[/code], [code]training[/code] or
## [code]research[/code]. A game can hand it on to [method FourXItem.works_on] without looking at
## it.
@abstract func queue() -> String

## Whether [param other] does the same, such as work on the same building.
@abstract func is_like(other: FourXJob) -> bool
