class_name FourXHealing
extends FourXJob
## Wounded units on their way back to health. They join the others together, when the last one is
## well.

var unit_id: String
var count: int


func _init(job_id: String, job_ends_ms: int, healed_id: String, healed_count: int) -> void:
	super(job_id, job_ends_ms)
	unit_id = healed_id
	count = healed_count


func queue() -> String:
	return "heal"


func is_like(other: FourXJob) -> bool:
	var healing := other as FourXHealing
	return healing != null and healing.unit_id == unit_id and healing.count == count
