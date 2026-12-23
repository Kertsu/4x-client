extends RefCounted
## The reasons for which the engine calls an order on the base a bad request. Any other reason that
## the rules of these orders find is a conflict with what the base is like now.

const REASONS: Array[String] = [
	"UNKNOWN_BUILDING",
	"UNKNOWN_SLOT",
	"UNKNOWN_UNIT",
	"UNKNOWN_RESEARCH",
	"UNKNOWN_ITEM",
	"UNKNOWN_ROLE",
	"UNKNOWN_SPAWN",
	"UNKNOWN_NODE",
	"UNKNOWN_FORMATION",
	"UNIT_CANNOT_FIGHT",
	"BAD_REQUEST",
	"INVALID_TARGET",
	"INVALID_COUNT",
]
