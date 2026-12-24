extends RefCounted
## Who asks to join which alliance on the fake server, by the engine's rules: a base asks one at
## most, and its next request takes the place of the last.

const IsoTime := preload("../shared/iso_time.gd")

## What the engine takes for an id.
const ID := "(?i)^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\\z"
## These two as well, although they have another form.
const SPECIAL_IDS: Array[String] = [
	"00000000-0000-0000-0000-000000000000", "ffffffff-ffff-ffff-ffff-ffffffffffff"
]

## By the id of the base that asks.
var _requests: Dictionary[String, Entry] = {}


class Entry:
	extends RefCounted
	var alliance_id: String
	var asked_ms: int


## Whether the engine looks at it at all.
static func is_id(text: String) -> bool:
	return text in SPECIAL_IDS or RegEx.create_from_string(ID).search(text) != null


func add(base_id: String, alliance_id: String, now_ms: int) -> void:
	var entry := Entry.new()
	entry.alliance_id = alliance_id
	entry.asked_ms = now_ms
	_requests[base_id] = entry


## Whether there was one.
func remove(base_id: String) -> bool:
	return _requests.erase(base_id)


## For an alliance that has ended.
func remove_all_to(alliance_id: String) -> void:
	for base_id: String in _bases_asking(alliance_id):
		_requests.erase(base_id)


func has(base_id: String, alliance_id: String) -> bool:
	return base_id in _requests and _requests[base_id].alliance_id == alliance_id


## With the fields of the engine's answer. Null for a base that doesn't ask.
func to_view(base_id: String) -> Variant:
	if base_id not in _requests:
		return null

	var entry := _requests[base_id]
	return {
		"baseId": base_id,
		"allianceId": entry.alliance_id,
		"requestedAt": IsoTime.from_unix_ms(entry.asked_ms),
	}


func list_to_view(alliance_id: String) -> Dictionary:
	return {"requests": _bases_asking(alliance_id).map(to_view)}


## Oldest first, and those of one moment by their id.
func _bases_asking(alliance_id: String) -> Array[String]:
	var asking: Array[String] = _requests.keys().filter(has.bind(alliance_id))
	asking.sort_custom(
		func(left: String, right: String) -> bool:
			var left_ms := _requests[left].asked_ms
			var right_ms := _requests[right].asked_ms
			return left < right if left_ms == right_ms else left_ms < right_ms
	)
	return asking
