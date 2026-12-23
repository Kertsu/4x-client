class_name FourXLevelRequirement
extends RefCounted
## A level the base needs: of one or several buildings, or of a research.

const BUILDING := "building"
const RESEARCH := "research"

## [constant BUILDING] or [constant RESEARCH].
var kind: String
var id: String
var level: int
## How many buildings have to be at [member level] or higher, in any slots. 1 for a research.
var count: int


func _init(needed_kind: String, needed_id: String, needed_level: int, needed_count: int) -> void:
	kind = needed_kind
	id = needed_id
	level = needed_level
	count = needed_count
