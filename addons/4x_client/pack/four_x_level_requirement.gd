class_name FourXLevelRequirement
extends RefCounted
## A level the base needs: of a building, or of a research.

const BUILDING := "building"
const RESEARCH := "research"

## [constant BUILDING] or [constant RESEARCH].
var kind: String
var id: String
var level: int


func _init(needed_kind: String, needed_id: String, needed_level: int) -> void:
	kind = needed_kind
	id = needed_id
	level = needed_level
