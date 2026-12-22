class_name FourXResearch
extends FourXJob
## A research on its way to its next level.

var research_id: String
## The level it has once this is done.
var level: int


func _init(job_id: String, job_ends_ms: int, researched_id: String, next_level: int) -> void:
	super(job_id, job_ends_ms)
	research_id = researched_id
	level = next_level


func queue() -> String:
	return "research"


func is_like(other: FourXJob) -> bool:
	var job := other as FourXResearch
	return job != null and job.research_id == research_id
