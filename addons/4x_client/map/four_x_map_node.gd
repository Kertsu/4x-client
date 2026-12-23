class_name FourXMapNode
extends RefCounted
## A place on the map where a resource can be gathered. Once it is empty it takes a while to fill up
## again. This is what it was like when you asked, so ask [method FourXMap.nodes_in] again for what
## it is like later.

const JsonRecord := preload("../shared/json_record.gd")
const NodeDefinition := preload("../pack/node_definition.gd")
const Pack := preload("../pack/pack.gd")

const MS_PER_SECOND := 1000.0

## The content pack's id of the place.
var id: String
var tile: Vector2i
var resource_id: String
var level: int
## How much it holds when it is full.
var amount: int
## How much is left in it. What somebody who is gathering there has taken so far still counts.
var left: int
## The [member FourXMapBase.id] of the base that is gathering there, or empty.
var occupied_by: String
## How long until an empty one is full again. 0 while something is left.
var seconds_until_full: float

## When it is full again, by the server's clock in Unix milliseconds. 0 while something is left.
var _full_ms := 0


## The level and the full amount are in the pack, and the rest in the server's answer.
static func of(entry: JsonRecord, pack: Pack) -> FourXMapNode:
	var node := FourXMapNode.new()
	node.id = entry.text("id")
	node.tile = Vector2i(entry.whole_number("x"), entry.whole_number("y"))
	node.resource_id = entry.text("resource")
	node.left = entry.whole_number("left")
	node.occupied_by = entry.text("occupiedBy", "")
	if entry.has("respawnsAt"):
		node._full_ms = entry.moment_ms("respawnsAt")

	var definition: NodeDefinition = pack.map.nodes.get(node.id)
	if definition:
		node.level = definition.level
		node.amount = floori(definition.amount)
	return node


## The same place at a later moment, on the server's clock.
func seen_at(now_ms: int) -> FourXMapNode:
	if _full_ms == 0:
		return self

	var seen := FourXMapNode.new()
	seen.id = id
	seen.tile = tile
	seen.resource_id = resource_id
	seen.level = level
	seen.amount = amount
	seen.left = amount if now_ms >= _full_ms else left
	seen.seconds_until_full = maxi(0, _full_ms - now_ms) / MS_PER_SECOND
	return seen
