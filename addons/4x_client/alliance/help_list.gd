extends "../part/part_state.gd"
## The upgrades that members of the player's alliance want help with, as one answer of the server
## lists them.

const HelpList := preload("help_list.gd")
const JsonRecord := preload("../shared/json_record.gd")

## Others ask, help and finish, and nobody tells.
const LIFE_MS := 10_000

## What ends first comes first, like the server's. Without what the members show.
var requests: Array[FourXHelpRequest] = []
## How many members can help one upgrade.
var most_helps: int


## `at_ms` is when the server said so. `own_id` is the player's base.
static func of(answer: JsonRecord, at_ms: int, own_id: String) -> HelpList:
	var list := HelpList.new()
	list.old_from_ms = at_ms + LIFE_MS
	list.most_helps = answer.whole_number("maxHelpers")
	for entry: JsonRecord in answer.records("requests"):
		list.requests.append(FourXHelpRequest.of(entry, own_id))
	return list


## The player's own request for this upgrade, or null.
func find_for(build: FourXBuild) -> FourXHelpRequest:
	for request: FourXHelpRequest in requests:
		if request.is_for(build):
			return request
	return null


## Null when it isn't there any more.
func find(request_id: String) -> FourXHelpRequest:
	for request: FourXHelpRequest in requests:
		if request.id == request_id:
			return request
	return null


## Whether somebody can still help with it.
func has_room(request: FourXHelpRequest) -> bool:
	return request.help_count < most_helps
