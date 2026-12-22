class_name FourXBuild
extends FourXJob
## A building on its way to its next level.

var building_id: String
## Which of the base's buildings of this kind it is. The first one is 0.
var slot: int
## The level it has once this is done.
var level: int


func _init(
	job_id: String, job_ends_ms: int, built_id: String, built_slot: int, next_level: int
) -> void:
	super(job_id, job_ends_ms)
	building_id = built_id
	slot = built_slot
	level = next_level


func queue() -> String:
	return "build"


func is_like(other: FourXJob) -> bool:
	var build := other as FourXBuild
	return build != null and build.building_id == building_id and build.slot == slot
