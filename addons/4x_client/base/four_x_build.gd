class_name FourXBuild
extends FourXJob
## A building on its way to its next level.

var building_id: String
## The level it has once this is done.
var level: int


func _init(job_id: String, job_ends_ms: int, built_id: String, next_level: int) -> void:
	super(job_id, job_ends_ms)
	building_id = built_id
	level = next_level


func queue() -> String:
	return "build"


func is_like(other: FourXJob) -> bool:
	var build := other as FourXBuild
	return build != null and build.building_id == building_id
