extends "../part/part_state.gd"
## Who asks to join the player's alliance, as one answer of the server describes it.

const JsonRecord := preload("../shared/json_record.gd")
const RequestList := preload("request_list.gd")

## Others ask and give up, and nobody tells.
const LIFE_MS := 10_000

## Without what the players show, which the answer doesn't have. Oldest first, like the server's.
var requests: Array[FourXJoinRequest] = []


static func of(answer: JsonRecord, at_ms: int) -> RequestList:
	var list := RequestList.new()
	list.old_from_ms = at_ms + LIFE_MS
	for entry: JsonRecord in answer.records("requests"):
		list.requests.append(FourXJoinRequest.of(entry))
	return list


## Of everybody who asks, in the same order.
func base_ids() -> Array[String]:
	var ids: Array[String] = []
	for request: FourXJoinRequest in requests:
		ids.append(request.base_id)
	return ids
