extends "../part/part_state.gd"
## The pictures and frames the player can put on, as one answer of the server describes them.

const JsonRecord := preload("../shared/json_record.gd")
const Unlocks := preload("unlocks.gd")

var avatar_ids: Array[String] = []
var frame_ids: Array[String] = []


static func of(answer: JsonRecord, _at_ms: int) -> Unlocks:
	var unlocks := Unlocks.new()
	unlocks.avatar_ids.assign(answer.list("avatars"))
	unlocks.frame_ids.assign(answer.list("frames"))
	return unlocks
