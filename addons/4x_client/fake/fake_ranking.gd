extends RefCounted
## Who has how many points in one run of an event, and in which order, by the engine's rules. It has
## what was saved, for everybody on the server.

const IsoTime := preload("../shared/iso_time.gd")

const PAGE_SIZE := 50

## A place as the engine names it in a cursor: the points, when they were reached, and the id.
const CURSOR := "^(\\d{1,15})/([^/]*)/(.+)$"

const NOT_FINAL := -1

## When it became final, or `NOT_FINAL`.
var final_ms := NOT_FINAL

## By base id, for those with points.
var _standings: Dictionary[String, Standing] = {}
## The standings in their order from when it became final. Until then this is empty.
var _final: Array[Standing] = []


class Standing:
	extends RefCounted
	var base_id: String
	var points: int
	## The moment of the last thing that scored.
	var reached_ms: int

	func is_before(other: Standing) -> bool:
		if points != other.points:
			return points > other.points
		if reached_ms != other.reached_ms:
			return reached_ms < other.reached_ms
		return base_id < other.base_id


func save(base_id: String, points: int, reached_ms: int) -> void:
	var standing := Standing.new()
	standing.base_id = base_id
	standing.points = points
	standing.reached_ms = reached_ms
	_standings[base_id] = standing
	if points <= 0:
		_standings.erase(base_id)


## Nothing that is saved after this changes it.
func finish(now_ms: int) -> void:
	_final = _sorted()
	final_ms = now_ms


## Everybody's place once it is final, the best first, with the engine's names.
func final_places() -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	for index: int in _final.size():
		places.append(_to_place(index, _final[index]))
	return places


static func is_cursor(cursor: String) -> bool:
	var parts := RegEx.create_from_string(CURSOR).search(cursor)
	return parts != null and IsoTime.is_valid(parts.get_string(2))


## The page after `cursor`, or the first one when that is empty, with the engine's names.
func to_view(cursor: String, own_id: String) -> Dictionary:
	var standings := _final if final_ms != NOT_FINAL else _sorted()
	var entries: Array[Dictionary] = []
	var own: Variant = null
	var next: Variant = null
	var finalized_at: Variant = null
	if final_ms != NOT_FINAL:
		finalized_at = IsoTime.from_unix_ms(final_ms)
	var before := _to_standing(cursor) if cursor else null
	var last: Standing
	for index: int in standings.size():
		var standing := standings[index]
		var entry := _to_place(index, standing)
		if standing.base_id == own_id:
			own = entry
		if before and not before.is_before(standing):
			continue
		if entries.size() < PAGE_SIZE:
			entries.append(entry)
			last = standing
		elif next == null:
			next = _to_cursor(last)

	return {
		"scope": "personal",
		"final": final_ms != NOT_FINAL,
		"finalizedAt": finalized_at,
		"entries": entries,
		"next": next,
		"me": own,
	}


func _to_place(index: int, standing: Standing) -> Dictionary:
	return {"rank": index + 1, "id": standing.base_id, "points": standing.points}


func _sorted() -> Array[Standing]:
	var sorted: Array[Standing] = _standings.values()
	sorted.sort_custom(func(one: Standing, other: Standing) -> bool: return one.is_before(other))
	return sorted


func _to_cursor(standing: Standing) -> String:
	var reached := IsoTime.from_unix_ms(standing.reached_ms)
	return "%d/%s/%s" % [standing.points, reached, standing.base_id]


func _to_standing(cursor: String) -> Standing:
	var parts := RegEx.create_from_string(CURSOR).search(cursor)
	var standing := Standing.new()
	standing.points = parts.get_string(1).to_int()
	standing.reached_ms = IsoTime.to_unix_ms(parts.get_string(2))
	standing.base_id = parts.get_string(3)
	return standing
