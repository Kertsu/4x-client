class_name FourXTraining
extends FourXJob
## Units in training. They join the base together, when the last one is ready.

var unit_id: String
var count: int


func _init(job_id: String, job_ends_ms: int, trained_id: String, trained_count: int) -> void:
	super(job_id, job_ends_ms)
	unit_id = trained_id
	count = trained_count


func queue() -> String:
	return "training"


func is_like(other: FourXJob) -> bool:
	var training := other as FourXTraining
	return training != null and training.unit_id == unit_id and training.count == count
