extends RefCounted
## The map of the content pack: how big it is, and what the pack puts on it. Every world has one
## like it.

const JsonRecord := preload("../shared/json_record.gd")
const NodeDefinition := preload("node_definition.gd")
const SpawnDefinition := preload("spawn_definition.gd")

## The engine's map for a pack without one.
const DEFAULT := {"width": 100, "height": 100, "secondsPerTile": 10}
const DEFAULT_BASE_SIZE := 2
## Where the pack doesn't say how much a request may show.
const NO_LIMIT := 0

## In tiles.
var size: Vector2i
## A base stands on this many tiles in both directions.
var base_size: int
## How long a march walks over one tile.
var seconds_per_tile: float
## The most tiles that one request may show, or `NO_LIMIT`.
var most_tiles_at_once: int
## By id.
var spawns: Dictionary[String, SpawnDefinition] = {}
var nodes: Dictionary[String, NodeDefinition] = {}


func _init(entry: JsonRecord) -> void:
	size = Vector2i(entry.whole_number("width"), entry.whole_number("height"))
	seconds_per_tile = entry.number("secondsPerTile")
	base_size = entry.whole_number("baseSize", DEFAULT_BASE_SIZE)
	most_tiles_at_once = entry.whole_number("maxViewportArea", NO_LIMIT)
	for spawn_entry: JsonRecord in entry.records("spawns", []):
		var spawn := SpawnDefinition.new(spawn_entry)
		spawns[spawn.id] = spawn
	for node_entry: JsonRecord in entry.records("nodes", []):
		var node := NodeDefinition.new(node_entry)
		nodes[node.id] = node
